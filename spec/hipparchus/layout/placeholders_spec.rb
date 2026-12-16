# frozen_string_literal: true

RSpec.describe Hipparchus::Layout::Placeholders do
  def placeholder(edge, layer)
    Hipparchus::Layout::Placeholder.new(edge: edge, layer: layer)
  end

  it "adds nothing when every edge connects adjacent layers" do
    edges = [edge("a", "b"), edge("b", "c")]
    graph = described_class.call([%w[a], %w[b], %w[c]], edges)
    expect(graph.layers).to eq([%w[a], %w[b], %w[c]])
    expect(graph.chains).to eq([%w[a b], %w[b c]])
  end

  it "puts a placeholder in the one layer an edge skips" do
    # a -> c skips layer 1, where b is
    graph = described_class.call([%w[a], %w[b], %w[c]], [edge("a", "b"), edge("b", "c"), edge("a", "c")])
    expect(graph.layers).to eq([%w[a], ["b", placeholder(2, 1)], %w[c]])
    expect(graph.chains[2]).to eq(["a", placeholder(2, 1), "c"])
  end

  it "puts a placeholder in every layer an edge skips" do
    layers = [%w[a], %w[b], %w[c], %w[d]]
    graph = described_class.call(layers, [edge("a", "b"), edge("b", "c"), edge("c", "d"), edge("a", "d")])
    expect(graph.chains[3]).to eq(["a", placeholder(3, 1), placeholder(3, 2), "d"])
  end

  it "gives each of several long edges between the same two tables its own placeholders" do
    edges = [edge("a", "b"), edge("b", "c"), edge("a", "c"), edge("a", "c")]
    graph = described_class.call([%w[a], %w[b], %w[c]], edges)
    expect(graph.layers[1]).to eq(["b", placeholder(2, 1), placeholder(3, 1)])
  end

  it "runs a chain from the upper table down, even for a flipped edge" do
    # b is a's parent, but cycle breaking put a above b
    flipped = Hipparchus::Layout::DirectedEdge.new(relationship: relationship("a", "b"), upper: "a", lower: "b")
    graph = described_class.call([%w[a], %w[x], %w[b]], [flipped])
    expect(graph.chains).to eq([["a", placeholder(0, 1), "b"]])
  end

  it "keeps the edges, in order, so chains can be matched to them" do
    edges = [edge("a", "b"), edge("a", "c")]
    graph = described_class.call([%w[a], %w[b], %w[c]], edges)
    expect(graph.edges).to eq(edges)
  end

  it "leaves the layers it was given unchanged" do
    layers = [%w[a], %w[b], %w[c]]
    described_class.call(layers, [edge("a", "c")])
    expect(layers).to eq([%w[a], %w[b], %w[c]])
  end

  it "connects only adjacent layers in every chain, on output from Cycles and Layers" do
    group = %w[a b c d e]
    relationships = [
      relationship("a", "b"), relationship("b", "c"), relationship("c", "a"),
      relationship("c", "d"), relationship("d", "e"), relationship("e", "c"),
      relationship("e", "a"), relationship("b", "e")
    ]
    edges = Hipparchus::Layout::Cycles.call(group, relationships)
    graph = described_class.call(Hipparchus::Layout::Layers.call(group, edges), edges)

    layer_of = {}
    graph.layers.each_with_index { |layer, i| layer.each { |node| layer_of[node] = i } }
    graph.chains.each do |chain|
      expect(chain.map { |node| layer_of[node] }).to eq((layer_of[chain.first]..layer_of[chain.last]).to_a)
    end
  end

  it "raises when an edge's upper table isn't above its lower table" do
    expect { described_class.call([%w[a b]], [edge("a", "b")]) }.to raise_error(ArgumentError, /not above/)
  end
end
