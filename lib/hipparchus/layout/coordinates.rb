# frozen_string_literal: true

module Hipparchus
  module Layout
    # Layout step 7: turns each layer's order into positions, using the box
    # sizes from {Sizing}.
    #
    # Vertically it's simple: layers stack top to bottom, each as tall as its
    # tallest box, +layer_gap+ apart, and every box sits on its layer's top.
    #
    # Horizontally, each node should sit centered on what it connects to,
    # but nodes in a layer must not overlap and must keep the order chosen in
    # step 6. Like {Crossings}, it sweeps down and then up a few times,
    # holding one layer still and moving the next:
    #
    # 1. Give each node a wish: the average x of its neighbors in the layer
    #    held still. A node with none there wishes to stay where it is.
    # 2. Place the layer as close to those wishes as possible, in order,
    #    keeping at least +node_gap+ between neighbors (see {#closest}).
    #
    # It starts from each layer packed tight and centered on the others, and
    # finally shifts everything so the leftmost box edge is at x = 0.
    module Coordinates
      ROUNDS = 4

      module_function

      # @param graph [LayeredGraph] from {Crossings}
      # @param boxes [Array<IR::Layout::Box>] from {Sizing}; may include
      #   tables from other groups, which are ignored
      # @param spacing [Spacing]
      # @return [Placement]
      def call(graph, boxes, spacing: Spacing.new)
        box_of = boxes.to_h { |box| [box.table, box] }
        width_of = ->(node) { node.is_a?(Placeholder) ? 0 : box_of.fetch(node).width }

        swept_layers = sweep(graph, width_of, spacing.node_gap)
        centers = shift_to_origin(swept_layers, width_of)

        tops, heights = layer_bands(graph.layers, box_of, spacing.layer_gap)

        placement_width = centers.map { |node, center| center + (width_of.call(node) / 2.0) }.max

        Placement.new(
          graph: graph, horizontal_center: centers, layer_tops: tops, layer_heights: heights,
          width: placement_width,
          height: tops.last + heights.last
        )
      end

      # Runs ROUNDS rounds of a down sweep then an up sweep, starting from
      # each layer packed tight and centered.
      #
      # @return [Hash{node => Numeric}] every node's center
      def sweep(graph, width_of, gap)
        uppers, lowers = Crossings.neighbors(graph.chains)
        centers = centered_start(graph.layers, width_of, gap)

        ROUNDS.times do
          # Down: each layer below the top moves toward the one above it.
          # graph.layers.drop(1).each { |layer| centers = centers.merge(place(layer, uppers, centers, width_of, gap)) }
          graph.layers.drop(1).each do |layer|
            placement = place(layer, uppers, centers, width_of, gap)
            centers = centers.merge(placement)
          end
          # Up: each layer above the bottom moves toward the one below it.
          graph.layers.reverse.drop(1).each do |layer|
            placement = place(layer, lowers, centers, width_of, gap)
            centers = centers.merge(placement)
          end
        end
        centers
      end

      # Each layer packed as tightly as allowed, centered on x = 0.
      #
      # @return [Hash{node => Numeric}]
      def centered_start(layers, width_of, gap)
        layers.each_with_object({}) do |layer, centers|
          offsets = packed_offsets(layer, width_of, gap)
          middle = offsets.last / 2.0
          layer.zip(offsets) { |node, offset| centers[node] = offset - middle }
        end
      end

      # Moves one layer's nodes as close to their wishes as order and spacing
      # allow. A wish is the average x of the node's neighbors -- which, for a
      # sweep, are all in the layer held still.
      #
      # @return [Hash{node => Numeric}] the layer's new centers
      def place(layer, neighbors_of, centers, width_of, gap)
        wishes = layer.map do |node|
          linked = neighbors_of.fetch(node, [])
          linked.empty? ? centers[node] : linked.sum { |neighbor| centers[neighbor] }.fdiv(linked.size)
        end
        layer.zip(closest(wishes, packed_offsets(layer, width_of, gap))).to_h
      end

      # How far each node's center is from the first node's when the layer
      # is packed as tightly as allowed: half of each box, plus the gap, plus
      # half of the next.
      #
      # @return [Array<Numeric>]
      def packed_offsets(layer, width_of, gap)
        layer.each_cons(2).reduce([0]) do |offsets, (left, right)|
          offsets << (offsets.last + (width_of.call(left) / 2.0) + gap + (width_of.call(right) / 2.0))
        end
      end

      # A run of neighboring nodes glued together by {#closest}: the sum of
      # their targets and how many there are. It sits at their average.
      Block = Data.define(:sum, :count) do
        def position
          sum.fdiv(count)
        end

        def merge(other)
          Block.new(sum: sum + other.sum, count: count + other.count)
        end
      end

      # The positions closest to +wishes+ (least total squared distance) such
      # that every node is at least its packed offset from the one before.
      #
      # Subtracting each node's packed offset turns the problem into: find
      # values in non-decreasing order, as close as possible to the targets
      # (wish - offset). That's solved exactly by merging blocks: take the
      # targets left to right, each as its own block sitting at its target.
      # Whenever a block sits left of the block before it, they collide, so
      # merge them into one block sitting at the average of all its members'
      # targets -- and check again against the block before that. Each node
      # ends up at its block's position plus its offset back. (This is known
      # as "pool adjacent violators".)
      #
      # @return [Array<Numeric>]
      def closest(wishes, offsets)
        blocks = []
        wishes.zip(offsets) do |wish, offset|
          blocks << Block.new(sum: wish - offset, count: 1)
          while blocks.size > 1 && blocks[-2].position > blocks[-1].position
            last = blocks.pop
            blocks[-1] = blocks[-1].merge(last)
          end
        end
        positions = blocks.flat_map { |block| [block.position] * block.count }
        positions.zip(offsets).map { |position, offset| position + offset }
      end

      # Moves every center so the leftmost box edge is at x = 0.
      def shift_to_origin(centers, width_of)
        left = centers.map { |node, center| center - (width_of.call(node) / 2.0) }.min
        centers.transform_values { |center| center - left }
      end

      # Each layer's top edge and height: as tall as its tallest box, stacked
      # +layer_gap+ apart.
      #
      # @return [Array(Array<Numeric>, Array<Numeric>)] tops and heights
      def layer_bands(layers, box_of, layer_gap)
        heights = layers.map do |layer|
          layer.reject { |node| node.is_a?(Placeholder) }.map { |table_name| box_of.fetch(table_name).height }.max || 0
        end
        tops = heights.each_index.map { |i| heights.take(i).sum + (i * layer_gap) }
        [tops, heights]
      end
    end
  end
end
