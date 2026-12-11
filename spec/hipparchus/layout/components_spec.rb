# frozen_string_literal: true

RSpec.describe Hipparchus::Layout::Components do
  def table(name)
    Hipparchus::IR::Table.new(
      name: name, schema: nil, comment: nil, columns: [],
      primary_key: [], foreign_keys: [], indexes: []
    )
  end

  # A relationship from the child table +from+ to the parent table +to+.
  def relationship(from, to)
    fk = Hipparchus::IR::ForeignKey.new(
      name: "#{from}_#{to}_fk", columns: ["#{to}_id"], to_table: to, to_schema: nil,
      primary_key: %w[id], on_delete: nil, on_update: nil
    )
    Hipparchus::IR::Relationship.new(
      foreign_key: fk, from_table: from, to_table: to,
      parent_cardinality: :one, child_cardinality: :many
    )
  end

  # Table names are given in schema order.
  def components(names, relationships)
    schema = Hipparchus::IR::Schema.new(
      adapter: "postgresql", database: "app", tables: names.map { |n| table(n) },
      extracted_at: Time.now, relationships: relationships
    )
    described_class.call(schema)
  end

  it "puts every table in its own group when there are no relationships" do
    expect(components(%w[a b c], [])).to eq([%w[a], %w[b], %w[c]])
  end

  it "groups two tables linked by a relationship" do
    expect(components(%w[authors books], [relationship("books", "authors")])).to eq([%w[authors books]])
  end

  it "groups tables linked only indirectly, through a chain" do
    # c -> b -> a: a and c share no relationship but are in the same group
    expect(components(%w[a b c], [relationship("b", "a"), relationship("c", "b")])).to eq([%w[a b c]])
  end

  it "groups tables that only share a parent" do
    # both point at a; neither points at the other
    expect(components(%w[a b c], [relationship("b", "a"), relationship("c", "a")])).to eq([%w[a b c]])
  end

  it "keeps unrelated groups apart" do
    groups = components(%w[a b c d], [relationship("b", "a"), relationship("d", "c")])
    expect(groups).to eq([%w[a b], %w[c d]])
  end

  it "doesn't let a self-reference join a table to anything" do
    expect(components(%w[a b], [relationship("a", "a")])).to eq([%w[a], %w[b]])
  end

  it "handles several relationships between the same two tables" do
    expect(components(%w[a b],
                      [relationship("b", "a"), relationship("b", "a"), relationship("a", "b")])).to eq([%w[a b]])
  end

  it "handles a cycle" do
    expect(components(%w[a b c],
                      [relationship("a", "b"), relationship("b", "c"), relationship("c", "a")])).to eq([%w[a b c]])
  end

  it "ignores a relationship to a table that isn't in the schema" do
    expect(components(%w[a b], [relationship("a", "elsewhere")])).to eq([%w[a], %w[b]])
  end

  describe "ordering" do
    it "lists larger groups first" do
      groups = components(%w[a b c d e], [relationship("d", "c"), relationship("e", "d")])
      expect(groups).to eq([%w[c d e], %w[a], %w[b]])
    end

    it "keeps groups of equal size in the order of their first table in the schema" do
      groups = components(%w[a b c d], [relationship("d", "b"), relationship("c", "a")])
      expect(groups).to eq([%w[a c], %w[b d]])
    end

    it "keeps tables inside a group in schema order, whichever way the relationships point" do
      groups = components(%w[a b c], [relationship("a", "c"), relationship("c", "b")])
      expect(groups).to eq([%w[a b c]])
    end
  end
end
