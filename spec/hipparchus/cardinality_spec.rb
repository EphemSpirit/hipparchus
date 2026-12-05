# frozen_string_literal: true

RSpec.describe Hipparchus::Cardinality do
  def column(name, **overrides)
    Hipparchus::IR::Column.new(
      **{ name: name, type: :integer, sql_type: "bigint", null: false, default: nil,
          primary_key: false, comment: nil, position: 1 }.merge(overrides)
    )
  end

  def table(name, **overrides)
    Hipparchus::IR::Table.new(
      **{ name: name, schema: "public", comment: nil, columns: [],
          primary_key: [], foreign_keys: [], indexes: [] }.merge(overrides)
    )
  end

  def fk(**overrides)
    Hipparchus::IR::ForeignKey.new(
      **{ name: "fk", columns: %w[other_id], to_table: "others", to_schema: "public",
          primary_key: %w[id], on_delete: nil, on_update: nil }.merge(overrides)
    )
  end

  def index(**overrides)
    Hipparchus::IR::Index.new(
      **{ name: "idx", columns: [], unique: false, using: "btree", where: nil }.merge(overrides)
    )
  end

  def schema(*tables)
    Hipparchus::IR::Schema.new(adapter: "postgresql", database: "app", tables: tables, extracted_at: Time.now)
  end

  def relationship_for(table)
    described_class.call(schema(table)).relationships.first
  end

  describe "child cardinality" do
    it "defaults to :many when nothing constrains the FK's columns to uniqueness" do
      t = table("books", columns: [column("other_id")], foreign_keys: [fk])
      expect(relationship_for(t).child_cardinality).to eq(:many)
    end

    it "is :one when a whole-table unique index covers exactly the FK's columns" do
      t = table("books",
                columns: [column("other_id")],
                foreign_keys: [fk],
                indexes: [index(columns: %w[other_id], unique: true)])
      expect(relationship_for(t).child_cardinality).to eq(:one)
    end

    it "is :one when a unique index's columns are a subset of a composite FK" do
      t = table("editions",
                columns: [column("book_id"), column("language"), column("format")],
                foreign_keys: [fk(columns: %w[book_id language], primary_key: %w[book_id language])],
                indexes: [index(columns: %w[book_id], unique: true)])
      expect(relationship_for(t).child_cardinality).to eq(:one)
    end

    it "is :many when the unique index only partly overlaps the FK's columns" do
      t = table("books",
                columns: [column("other_id"), column("other_kind")],
                foreign_keys: [fk],
                indexes: [index(columns: %w[other_id other_kind], unique: true)])
      expect(relationship_for(t).child_cardinality).to eq(:many)
    end

    it "ignores a partial unique index (WHERE predicate)" do
      t = table("books",
                columns: [column("other_id")],
                foreign_keys: [fk],
                indexes: [index(columns: %w[other_id], unique: true, where: "other_id IS NOT NULL")])
      expect(relationship_for(t).child_cardinality).to eq(:many)
    end

    it "treats the primary key as a unique constraint (shared-PK 1:1 pattern)" do
      t = table("profiles",
                columns: [column("user_id", primary_key: true)],
                primary_key: %w[user_id],
                foreign_keys: [fk(columns: %w[user_id])])
      expect(relationship_for(t).child_cardinality).to eq(:one)
    end
  end

  describe "parent cardinality" do
    it "is :one when every FK column is NOT NULL" do
      t = table("books", columns: [column("other_id", null: false)], foreign_keys: [fk])
      expect(relationship_for(t).parent_cardinality).to eq(:one)
    end

    it "is :zero_or_one when any FK column is nullable" do
      t = table("books", columns: [column("other_id", null: true)], foreign_keys: [fk])
      expect(relationship_for(t).parent_cardinality).to eq(:zero_or_one)
    end

    it "is :zero_or_one when any column of a composite FK is nullable" do
      t = table("editions",
                columns: [column("book_id", null: false), column("language", null: true)],
                foreign_keys: [fk(columns: %w[book_id language], primary_key: %w[book_id language])])
      expect(relationship_for(t).parent_cardinality).to eq(:zero_or_one)
    end
  end

  describe "relationship identity" do
    it "carries the owning and referenced table names, and the source foreign key" do
      the_fk = fk(name: "fk_books_other_id")
      t = table("books", schema: "public", columns: [column("other_id")], foreign_keys: [the_fk])
      rel = relationship_for(t)

      expect(rel.from_table).to eq("public.books")
      expect(rel.to_table).to eq("public.others")
      expect(rel.foreign_key).to equal(the_fk)
    end

    it "handles a self-referential FK without confusing the two ends" do
      self_fk = fk(name: "fk_employees_manager", columns: %w[manager_id], to_table: "employees")
      t = table("employees", columns: [column("manager_id", null: true)], foreign_keys: [self_fk])
      rel = relationship_for(t)

      expect(rel.from_table).to eq("public.employees")
      expect(rel.to_table).to eq("public.employees")
      expect(rel.parent_cardinality).to eq(:zero_or_one)
      expect(rel.child_cardinality).to eq(:many)
    end

    it "keeps multiple foreign keys between the same two tables distinct" do
      author_fk = fk(name: "fk_books_author", columns: %w[author_id], to_table: "people")
      editor_fk = fk(name: "fk_books_editor", columns: %w[editor_id], to_table: "people")
      t = table("books",
                columns: [column("author_id", null: false), column("editor_id", null: true)],
                foreign_keys: [author_fk, editor_fk])

      rels = described_class.call(schema(t)).relationships
      expect(rels.map { |r| r.foreign_key.name }).to eq(%w[fk_books_author fk_books_editor])
      expect(rels.map(&:parent_cardinality)).to eq(%i[one zero_or_one])
    end
  end

  describe "a many-to-many via a join table, plus an unrelated fan-out parent" do
    # books <-genre_id- genres (plain many-to-one)
    # books <-book_id-, authors <-author_id- authorships (the M:N join table)
    # A pure M:N is two independent one-to-many relationships on the join
    # table, not a single relationship -- there's no FK directly between
    # books and authors to infer from.
    let(:genres) { table("genres", schema: "public") }
    let(:authors) { table("authors", schema: "public") }
    let(:books) do
      table("books", schema: "public",
                     columns: [column("genre_id", null: false)],
                     foreign_keys: [fk(name: "fk_books_genre", columns: %w[genre_id], to_table: "genres")])
    end
    let(:authorships) do
      table("authorships", schema: "public",
                           columns: [column("book_id", null: false), column("author_id", null: false)],
                           primary_key: %w[book_id author_id],
                           foreign_keys: [
                             fk(name: "fk_authorships_book", columns: %w[book_id], to_table: "books"),
                             fk(name: "fk_authorships_author", columns: %w[author_id], to_table: "authors")
                           ])
    end
    let(:relationships) { described_class.call(schema(genres, authors, books, authorships)).relationships }

    def relationship(name)
      relationships.find { |r| r.foreign_key.name == name }
    end

    it "infers all three relationships independently" do
      expect(relationships.map { |r| r.foreign_key.name })
        .to eq(%w[fk_books_genre fk_authorships_book fk_authorships_author])
    end

    it "treats books as both a child (of genres) and a parent (of authorships)" do
      expect(relationship("fk_books_genre").from_table).to eq("public.books")
      expect(relationship("fk_books_genre").to_table).to eq("public.genres")
      expect(relationship("fk_authorships_book").to_table).to eq("public.books")
    end

    it "gives the join table's two FKs many-to-one cardinality on both sides" do
      book_leg = relationship("fk_authorships_book")
      author_leg = relationship("fk_authorships_author")

      # each authorship row belongs to exactly one book and one author...
      expect(book_leg.parent_cardinality).to eq(:one)
      expect(author_leg.parent_cardinality).to eq(:one)
      # ...but the composite PK (book_id, author_id) doesn't make either
      # column alone unique, so a book/author still has many authorships.
      expect(book_leg.child_cardinality).to eq(:many)
      expect(author_leg.child_cardinality).to eq(:many)
    end

    it "does not conflate the unrelated genre relationship with the join table" do
      expect(relationship("fk_books_genre").child_cardinality).to eq(:many)
      expect(relationship("fk_books_genre").parent_cardinality).to eq(:one)
    end
  end

  describe ".call" do
    it "gathers relationships from every table in the schema, in table order" do
      a = table("books", schema: "public", columns: [column("author_id")],
                         foreign_keys: [fk(name: "fk_a", columns: %w[author_id], to_table: "authors")])
      b = table("editions", schema: "public", columns: [column("book_id")],
                            foreign_keys: [fk(name: "fk_b", columns: %w[book_id], to_table: "books")])

      result = described_class.call(schema(a, b))
      expect(result.relationships.map { |r| r.foreign_key.name }).to eq(%w[fk_a fk_b])
    end

    it "leaves the rest of the schema untouched" do
      s = schema(table("authors"))
      result = described_class.call(s)
      expect(result.adapter).to eq(s.adapter)
      expect(result.tables).to eq(s.tables)
    end
  end
end
