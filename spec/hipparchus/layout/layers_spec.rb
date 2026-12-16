# frozen_string_literal: true

RSpec.describe Hipparchus::Layout::Layers do
  # An edge placing +upper+ above +lower+, as an unflipped parent -> child
  # edge from Cycles would.
  def edge(upper, lower)
    Hipparchus::Layout::DirectedEdge.new(relationship: relationship(lower, upper), upper: upper, lower: lower)
  end

  it "puts a table on its own in a single layer" do
    expect(described_class.call(%w[a], [])).to eq([%w[a]])
  end

  it "puts each table one layer below the table above it in a chain" do
    expect(described_class.call(%w[a b c], [edge("a", "b"), edge("b", "c")])).to eq([%w[a], %w[b], %w[c]])
  end

  it "follows the edge's direction, not the order of the group" do
    expect(described_class.call(%w[a b], [edge("b", "a")])).to eq([%w[b], %w[a]])
  end

  it "shares a layer between tables with the same depth" do
    # a above b and c; both above d
    edges = [edge("a", "b"), edge("a", "c"), edge("b", "d"), edge("c", "d")]
    expect(described_class.call(%w[a b c d], edges)).to eq([%w[a], %w[b c], %w[d]])
  end

  it "places a table by the longest chain leading down to it, not the shortest" do
    # c is directly below a, but also below a through b
    edges = [edge("a", "b"), edge("b", "c"), edge("a", "c")]
    expect(described_class.call(%w[a b c], edges)).to eq([%w[a], %w[b], %w[c]])
  end

  describe "tables with nothing above them" do
    it "moves one down to just above its child" do
      # users -> orders -> items, and products -> items: products goes beside
      # orders, just above items, instead of at the top beside users
      edges = [edge("users", "orders"), edge("orders", "items"), edge("products", "items")]
      layers = described_class.call(%w[items orders products users], edges)
      expect(layers).to eq([%w[users], %w[orders products], %w[items]])
    end

    it "stops just above its highest child when it has several" do
      # a -> b -> c -> d; r is the parent of both c and d, so it stops above c
      edges = [edge("a", "b"), edge("b", "c"), edge("c", "d"), edge("r", "c"), edge("r", "d")]
      layers = described_class.call(%w[a b c d r], edges)
      expect(layers).to eq([%w[a], %w[b r], %w[c], %w[d]])
    end

    it "stays at the top when a child is in the next layer" do
      edges = [edge("a", "b"), edge("b", "c"), edge("a", "c")]
      expect(described_class.call(%w[a b c], edges).first).to eq(%w[a])
    end

    it "never moves a table that has something above it" do
      # p is below a, so it stays right under a even though its child e is far below
      edges = [edge("a", "b"), edge("b", "c"), edge("c", "e"), edge("a", "p"), edge("p", "e")]
      layers = described_class.call(%w[a b c e p], edges)
      expect(layers).to eq([%w[a], %w[b p], %w[c], %w[e]])
    end
  end

  it "keeps group order within each layer" do
    edges = [edge("d", "a"), edge("d", "c"), edge("d", "b")]
    expect(described_class.call(%w[a b c d], edges)).to eq([%w[d], %w[a b c]])
  end

  it "uses a flipped edge's direction like any other" do
    # b is a's parent, but cycle breaking put a above b
    flipped = Hipparchus::Layout::DirectedEdge.new(relationship: relationship("a", "b"), upper: "a", lower: "b")
    expect(described_class.call(%w[a b], [flipped])).to eq([%w[a], %w[b]])
  end

  it "handles several edges between the same two tables" do
    expect(described_class.call(%w[a b], [edge("a", "b"), edge("a", "b")])).to eq([%w[a], %w[b]])
  end

  it "puts every upper table in a higher layer than its lower table, on output from Cycles" do
    group = %w[a b c d e]
    relationships = [
      relationship("a", "b"), relationship("b", "c"), relationship("c", "a"),
      relationship("c", "d"), relationship("d", "e"), relationship("e", "c"),
      relationship("e", "a"), relationship("b", "e")
    ]
    edges = Hipparchus::Layout::Cycles.call(group, relationships)
    layer_of = {}
    described_class.call(group, edges).each_with_index do |layer, i|
      layer.each { |table_name| layer_of[table_name] = i }
    end

    edges.each { |e| expect(layer_of[e.upper]).to be < layer_of[e.lower] }
  end

  it "raises when the edges still contain a cycle" do
    expect { described_class.call(%w[a b], [edge("a", "b"), edge("b", "a")]) }
      .to raise_error(ArgumentError, /cycle/)
  end
end
