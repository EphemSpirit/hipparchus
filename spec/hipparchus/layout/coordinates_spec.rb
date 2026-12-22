# frozen_string_literal: true

RSpec.describe Hipparchus::Layout::Coordinates do
  let(:spacing) { Hipparchus::Layout::Spacing.new(node_gap: 10, layer_gap: 20) }

  # Layers top to bottom; edges that skip a layer get placeholders.
  def place(layers, edges, boxes)
    described_class.call(Hipparchus::Layout::Placeholders.call(layers, edges), boxes, spacing: spacing)
  end

  describe ".closest" do
    # offsets are how far each node must be from the first: here 50 apart
    it "leaves wishes alone when they're already far enough apart" do
      expect(described_class.closest([0, 100], [0, 50])).to eq([0, 100])
    end

    it "spreads two nodes that want the same spot evenly around it" do
      expect(described_class.closest([0, 0], [0, 50])).to eq([-25.0, 25.0])
    end

    it "merges a collision into the block before it when that collides too" do
      # targets 0, 50, -100: the third collides with the second, and the
      # merged pair (-25) then collides with the first, so all three move
      # together to the average target, -50 / 3
      positions = described_class.closest([0, 100, 0], [0, 50, 100])
      expect(positions).to match([be_within(1e-9).of(-50 / 3.0), be_within(1e-9).of(100 / 3.0),
                                  be_within(1e-9).of(250 / 3.0)])
    end
  end

  describe "horizontal positions" do
    it "centers a child under its parent" do
      placement = place([%w[a], %w[b]], [edge("a", "b")], [box("a", 100, 10), box("b", 40, 10)])
      expect(placement.horizontal_center).to eq("a" => 50.0, "b" => 50.0)
    end

    it "centers a parent over its two children, which sit a gap apart" do
      boxes = [box("a", 20, 10), box("b", 40, 10), box("c", 40, 10)]
      placement = place([%w[a], %w[b c]], [edge("a", "b"), edge("a", "c")], boxes)
      expect(placement.horizontal_center).to eq("a" => 45.0, "b" => 20.0, "c" => 70.0)
    end

    it "gives a placeholder no width, only the gap beside it" do
      # a -> c skips layer 1, so a placeholder sits beside b there
      boxes = [box("a", 40, 10), box("b", 40, 10), box("c", 40, 10)]
      placement = place([%w[a], %w[b], %w[c]], [edge("a", "b"), edge("b", "c"), edge("a", "c")], boxes)
      placeholder = placement.graph.layers[1].last
      expect(placement.horizontal_center[placeholder] - placement.horizontal_center["b"]).to be >= 20 + 10
    end

    it "shifts everything so the leftmost box edge is at 0, and measures the width" do
      boxes = [box("a", 20, 10), box("b", 40, 10), box("c", 40, 10)]
      placement = place([%w[a], %w[b c]], [edge("a", "b"), edge("a", "c")], boxes)
      expect(placement.horizontal_center["b"] - 20).to eq(0)
      expect(placement.width).to eq(placement.horizontal_center["c"] + 20)
    end
  end

  describe "vertical positions" do
    let(:placement) do
      boxes = [box("a", 10, 30), box("b", 10, 50), box("c", 10, 20), box("d", 10, 10)]
      place([%w[a], %w[b c], %w[d]], [edge("a", "b"), edge("a", "c"), edge("b", "d")], boxes)
    end

    it "makes each layer as tall as its tallest box" do
      expect(placement.layer_heights).to eq([30, 50, 10])
    end

    it "stacks the layers a gap apart" do
      expect(placement.layer_tops).to eq([0, 30 + 20, 30 + 20 + 50 + 20]) # [0, 50, 120]
    end

    it "measures the height down to the bottom of the last layer" do
      expect(placement.height).to eq(120 + 10)
    end
  end

  it "places a single table at the origin" do
    placement = place([%w[a]], [], [box("a", 80, 40)])
    expect([placement.horizontal_center, placement.width, placement.height]).to eq([{ "a" => 40.0 }, 80.0, 40])
  end

  it "ignores boxes for tables outside the group" do
    placement = place([%w[a]], [], [box("a", 80, 40), box("elsewhere", 500, 500)])
    expect(placement.horizontal_center.keys).to eq(%w[a])
  end

  context "with the whole pipeline on a small shop schema" do
    let(:group) { %w[order_items orders organizations products reviews users] }
    let(:boxes) do
      Hipparchus::Layout::Sizing.call(schema(*group.map { |name| table(name, columns: [column("id")]) }))
    end
    let(:placement) do
      relationships = [
        relationship("order_items", "orders"), relationship("order_items", "products"),
        relationship("orders", "users"), relationship("organizations", "users"),
        relationship("reviews", "users"), relationship("reviews", "products"),
        relationship("users", "organizations")
      ]
      layout = Hipparchus::Layout
      edges = layout::Cycles.call(group, relationships)
      graph = layout::Crossings.call(layout::Placeholders.call(layout::Layers.call(group, edges), edges))
      described_class.call(graph, boxes, spacing: spacing)
    end

    # Each node's left and right edges.
    def extent(node)
      width = node.is_a?(Hipparchus::Layout::Placeholder) ? 0 : boxes.find { |b| b.table == node }.width
      [placement.horizontal_center[node] - (width / 2.0), placement.horizontal_center[node] + (width / 2.0)]
    end

    it "keeps each layer in order with at least the gap between neighbors" do
      placement.graph.layers.each do |layer|
        layer.each_cons(2) do |left, right|
          expect(extent(right).first - extent(left).last).to be >= 10 - 1e-9
        end
      end
    end

    it "starts at x = 0 and ends at the group's width" do
      edges = placement.horizontal_center.keys.map { |node| extent(node) }
      expect(edges.map(&:first).min).to be_within(1e-9).of(0)
      expect(edges.map(&:last).max).to be_within(1e-9).of(placement.width)
    end
  end
end
