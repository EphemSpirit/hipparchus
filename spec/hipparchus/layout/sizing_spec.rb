# frozen_string_literal: true

RSpec.describe Hipparchus::Layout::Sizing do
  # Whole-number metrics so every expected value below can be checked by hand:
  # one character is 1 unit wide, one line is 10 tall.
  let(:metrics) do
    Hipparchus::Layout::Metrics.new(char_width: 1, line_height: 10, padding_x: 2, padding_y: 1, column_gap: 3)
  end

  def column(name, sql_type)
    Hipparchus::IR::Column.new(
      name: name, type: :string, sql_type: sql_type, null: false, default: nil,
      primary_key: false, comment: nil, position: 1
    )
  end

  def table(name, columns: [], schema: nil)
    Hipparchus::IR::Table.new(
      name: name, schema: schema, comment: nil, columns: columns,
      primary_key: [], foreign_keys: [], indexes: []
    )
  end

  def schema(*tables)
    Hipparchus::IR::Schema.new(adapter: "postgresql", database: "app", tables: tables, extracted_at: Time.now)
  end

  def box_for(table)
    described_class.call(schema(table), metrics: metrics).first
  end

  describe "a table whose rows are wider than its name" do
    # name column: "email" = 5; type column: "bigint" = 6
    # subject(:box) { box_for(table("users", columns: [column("id", "bigint"), column("email", "text")])) }
    subject(:box) do
      tbl = table("users", columns: [column("id", "bigint"), column("email", "text")])
      box_for(tbl)
    end

    it "is as wide as the widest name + gap + widest type, plus side padding" do
      expect(box.width).to eq(2 + 5 + 3 + 6 + 2) # 18
    end

    it "has a header one line tall plus vertical padding" do
      expect(box.header_height).to eq(1 + 10 + 1) # 12
    end

    it "is as tall as the header plus one line per row plus vertical padding" do
      expect(box.height).to eq(12 + 1 + (2 * 10) + 1) # 34
    end

    it "lines every type up just past the widest column name" do
      expect(box.type_offset).to eq(2 + 5 + 3) # 10
    end

    it "stacks the rows below the header in column order" do
      expect(box.rows.map(&:column)).to eq(%w[id email])
      expect(box.rows.map(&:type)).to eq(%w[bigint text])
      expect(box.rows.map(&:top)).to eq([13, 23])
      expect(box.rows.map(&:height)).to eq([10, 10])
    end

    it "finds a row by column name and reports its middle, where edges attach" do
      expect(box.row("email").middle).to eq(28.0)
      expect(box.row("missing")).to be_nil
    end
  end

  it "is as wide as the header when the table name is wider than any row" do
    box = box_for(table("very_long_table_name", columns: [column("id", "int")]))
    expect(box.width).to eq(2 + 20 + 2) # 24, not 2 + (2 + 3 + 3) + 2
  end

  it "labels the box with the schema-qualified name and measures that" do
    box = box_for(table("users", schema: "public"))
    expect(box.table).to eq("public.users")
    expect(box.width).to eq(2 + 12 + 2)
  end

  it "draws a table with no columns as just its header" do
    box = box_for(table("empty"))
    expect(box.rows).to eq([])
    expect(box.width).to eq(2 + 5 + 2)
    expect(box.height).to eq(box.header_height)
  end

  it "returns one box per table, in schema order" do
    boxes = described_class.call(schema(table("a"), table("b")), metrics: metrics)
    expect(boxes.map(&:table)).to eq(%w[a b])
  end

  it "defaults to Courier 12pt metrics" do
    box = described_class.call(schema(table("users", schema: "public", columns: [column("id", "bigint")]))).first
    expect(box.width).to be_within(1e-9).of([12 * 7.2, (2 * 7.2) + 16 + (6 * 7.2)].max + 16) # 102.4
    expect(box.height).to eq(26 + 4 + 18 + 4)
  end
end
