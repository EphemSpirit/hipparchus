# frozen_string_literal: true

RSpec.describe Hipparchus::Layout::Crossings do
  # Layers are given top to bottom; edges that skip a layer get placeholders.
  def graph(layers, edges)
    Hipparchus::Layout::Placeholders.call(layers, edges)
  end

  describe ".count" do
    it "counts two lines whose ends are in opposite orders as one crossing" do
      # a -> d and b -> c form an X
      count = described_class.count(graph([%w[a b], %w[c d]], [edge("a", "d"), edge("b", "c")]))
      expect(count).to eq(1)
    end

    it "doesn't count lines that share an end" do
      count = described_class.count(graph([%w[a b], %w[c d]], [edge("a", "c"), edge("b", "c")]))
      expect(count).to eq(0)
    end

    it "counts each of several edges between the same two tables" do
      edges = [edge("a", "d"), edge("a", "d"), edge("b", "c")]
      expect(described_class.count(graph([%w[a b], %w[c d]], edges))).to eq(2)
    end

    it "counts crossings on the pieces of a long edge" do
      # a -> d skips layer 1, where its placeholder goes after c, crossing b -> c
      count = described_class.count(graph([%w[a b], %w[c], %w[d]], [edge("a", "d"), edge("b", "c")]))
      expect(count).to eq(1)
    end

    it "agrees with checking every pair of lines, on random layer pairs" do
      random = Random.new(42)
      50.times do
        top = (0...random.rand(1..8)).map { |i| "t#{i}" }
        bottom = (0...random.rand(1..8)).map { |i| "b#{i}" }
        edges = Array.new(random.rand(0..20)) { edge(top.sample(random: random), bottom.sample(random: random)) }

        # The direct definition: two lines cross when their ends are in opposite orders.
        brute_force = edges.combination(2).count do |one, other|
          ((top.index(one.upper) - top.index(other.upper)) *
            (bottom.index(one.lower) - bottom.index(other.lower))).negative?
        end
        expect(described_class.count(graph([top, bottom], edges))).to eq(brute_force)
      end
    end
  end

  describe ".call" do
    it "untangles two crossing lines" do
      result = described_class.call(graph([%w[a b], %w[c d]], [edge("a", "d"), edge("b", "c")]))
      expect(result.layers).to eq([%w[a b], %w[d c]])
      expect(described_class.count(result)).to eq(0)
    end

    it "untangles three lines that all cross each other" do
      edges = [edge("a", "f"), edge("b", "e"), edge("c", "d")]
      result = described_class.call(graph([%w[a b c], %w[d e f]], edges))
      expect(result.layers).to eq([%w[a b c], %w[f e d]])
    end

    it "untangles a long edge by moving its placeholder" do
      result = described_class.call(graph([%w[a b], %w[c], %w[d]], [edge("a", "d"), edge("b", "c")]))
      expect(described_class.count(result)).to eq(0)
    end

    it "leaves an order that has no crossings alone" do
      # sorting by barycenter alone would move d ahead of c; there's nothing to gain
      result = described_class.call(graph([%w[a], %w[b c d]], [edge("a", "d")]))
      expect(result.layers).to eq([%w[a], %w[b c d]])
    end

    it "only reorders within layers, and keeps the edges and chains" do
      given = graph([%w[a b], %w[c d]], [edge("a", "d"), edge("b", "c")])
      result = described_class.call(given)
      expect(result.layers.map(&:sort)).to eq(given.layers.map(&:sort))
      expect(result.edges).to eq(given.edges)
      expect(result.chains).to eq(given.chains)
    end

    context "with output from Cycles, Layers and Placeholders" do
      let(:given) do
        group = %w[a b c d e f g]
        relationships = [
          relationship("a", "b"), relationship("b", "c"), relationship("c", "a"),
          relationship("c", "d"), relationship("d", "e"), relationship("e", "c"),
          relationship("e", "a"), relationship("b", "e"), relationship("f", "a"),
          relationship("g", "b"), relationship("f", "d"), relationship("g", "e")
        ]
        edges = Hipparchus::Layout::Cycles.call(group, relationships)
        Hipparchus::Layout::Placeholders.call(Hipparchus::Layout::Layers.call(group, edges), edges)
      end

      it "ends up with fewer crossings than it was given" do
        # 13 in the order it's given; 2 after, at the time of writing
        expect(described_class.count(described_class.call(given))).to be < described_class.count(given)
      end

      it "keeps every node in its layer" do
        result = described_class.call(given)
        expect(result.layers.map { |layer| layer.map(&:to_s).sort })
          .to eq(given.layers.map { |layer| layer.map(&:to_s).sort })
      end
    end
  end
end
