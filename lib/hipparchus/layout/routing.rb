# frozen_string_literal: true

module Hipparchus
  module Layout
    # Layout step 8: draws every relationship as a line of horizontal and
    # vertical segments between the boxes {Coordinates} placed.
    #
    # A normal line, from a child box up to its parent above:
    #
    #           +----------+
    #           |  parent  |
    #           +----------+
    #                 |          <- into the parent's bottom edge, at a port
    #       +---------+          <- a sideways jog, in the gap between layers
    #       |
    #       |  +----------+
    #       |  |  child   |      <- up a lane beside the child box
    #       +--|  fk_id   |      <- out of the side, at the foreign key's row
    #          +----------+
    #
    # It's built in four passes:
    #
    # 1. Lanes ({Lanes}): each child end leaves its box's side at the
    #    foreign key's row, out to a lane. A line leaves on the side facing where it's
    #    going. Each line on a side gets its own lane, so lines never run on
    #    top of each other, and every lane fits in half the gap between
    #    boxes, so lanes from neighboring boxes never meet.
    # 2. Ports ({Ports}): each parent end enters its box's bottom edge (top edge, if
    #    cycle breaking flipped the edge). Ports are spread evenly along the
    #    edge, sorted by where their lines come from, so they don't cross
    #    each other.
    # 3. Tracks ({Tracks}): in each gap between layers, a line that has to
    #    move sideways does it at a track height of its own. Lines whose
    #    sideways runs don't overlap can share a track.
    # 4. Paths: each line's corners are collected from its child end up
    #    through its placeholders to its parent end.
    #
    # Self-references aren't in the layered graph (cycle breaking leaves them
    # out). Each one becomes a loop on its box's side: out from the foreign
    # key's row, along a lane, and back in at the referenced row.
    module Routing
      module_function

      # @param placement [Placement] from {Coordinates}
      # @param boxes [Array<IR::Layout::Box>] from {Sizing}
      # @param relationships [Array<IR::Relationship>] every relationship in
      #   the schema; only self-references within this group are used, since
      #   the others are already in the graph's edges
      # @param spacing [Spacing] the same one given to {Coordinates}
      # @return [Array<IR::Layout::Line>] one per graph edge, in edge order,
      #   then one per self-reference
      def call(placement, boxes, relationships, spacing: Spacing.new)
        graph = placement.graph
        centers = placement.horizontal_center
        frames = frames_for(placement, boxes)
        loops = relationships.select { |relationship| self_reference_in?(relationship, frames) }

        stubs = Lanes.call(graph, frames, centers, loops, spacing.node_gap)
        ports = Ports.call(graph, frames, centers, stubs)
        passages = passages(graph, centers, stubs, ports)
        jogs = jog_heights(placement, passages)

        edge_lines = graph.edges.each_with_index.map do |edge, index|
          points = path(edge, passages[index], jogs[index], stubs.fetch(index).first, ports.fetch(index))
          IR::Layout::Line.new(relationship: edge.relationship, points: points)
        end
        edge_lines + loops.map { |relationship| loop_line(relationship, stubs.fetch(relationship)) }
      end

      # Every table's {IR::Layout::Frame}, by table name.
      #
      # @return [Hash{String => IR::Layout::Frame}]
      def frames_for(placement, boxes)
        box_of = boxes.to_h { |box| [box.table, box] }
        placement.graph.layers.each_with_index.with_object({}) do |(layer, index), frames|
          layer.each do |node|
            next if node.is_a?(Placeholder)

            box = box_of.fetch(node)
            left = placement.horizontal_center[node] - (box.width / 2.0)
            frames[node] = IR::Layout::Frame.new(box: box, left: left, top: placement.layer_tops[index])
          end
        end
      end

      def self_reference_in?(relationship, frames)
        relationship.from_table == relationship.to_table && frames.key?(relationship.from_table)
      end

      # The x where each edge runs vertically through each layer of its
      # chain: its lane at the child end, its port at the parent end, and
      # the placeholder's x in between.
      #
      # @return [Array<Array<Numeric>>] per edge, one x per chain node
      def passages(graph, centers, stubs, ports)
        graph.edges.each_with_index.map do |edge, index|
          graph.chains[index].map do |node|
            if node.is_a?(Placeholder) then centers.fetch(node)
            elsif node == edge.relationship.from_table then stubs.fetch(index).first.lane_x
            else ports.fetch(index).x
            end
          end
        end
      end

      # Pass 3: the height of every sideways jog. A line jogs in a gap
      # between layers when it runs through the two layers at different x.
      # Each gap's jogs are put on tracks ({Tracks}), and the tracks are
      # spread evenly down the gap.
      #
      # @return [Array<Hash{Integer => Numeric}>] per edge: the height of
      #   each jog, by step along its chain (0 for the jog below its first
      #   node). A step with no jog isn't in the hash.
      def jog_heights(placement, passages)
        graph = placement.graph
        layer_of = graph.layers.each_with_index.flat_map { |layer, index| layer.map { |node| [node, index] } }.to_h
        by_gap = {}
        graph.chains.each_with_index do |chain, index|
          first_layer = layer_of.fetch(chain.first)
          passages[index].each_cons(2).with_index do |(upper_x, lower_x), step|
            next if upper_x == lower_x

            (by_gap[first_layer + step] ||= []) << [[upper_x, lower_x], [index, step]]
          end
        end

        heights = Array.new(graph.edges.size) { {} }
        by_gap.each { |gap, jogs| spread_tracks(placement, gap, jogs, heights) }
        heights
      end

      # Gives one gap's jogs their heights: track 0 nearest the top.
      def spread_tracks(placement, gap, jogs, heights)
        assigned = Tracks.call(jogs.map(&:first))
        top = placement.layer_tops[gap] + placement.layer_heights[gap]
        depth = placement.layer_tops[gap + 1] - top
        count = assigned.max + 1
        jogs.zip(assigned) do |(_xs, (index, step)), track|
          heights[index][step] = top + (depth * (track + 1) / (count + 1.0))
        end
      end

      # Pass 4: one edge's corners, from its child end to its parent end.
      #
      # It walks the chain from the top: the upper end, a pair of corners
      # for each jog, then the lower end. That runs parent to child for a
      # normal edge, so it's turned around to start at the child.
      #
      # @param passage [Array<Numeric>] the edge's x in each layer
      # @param jogs [Hash{Integer => Numeric}] the edge's jog heights
      # @param stub [Lanes::Stub] the child end
      # @param port [IR::Layout::Point] the parent end
      # @return [Array<IR::Layout::Point>]
      def path(edge, passage, jogs, stub, port)
        child_end = [point(stub.side_x, stub.y), point(stub.lane_x, stub.y)]
        jog_corners = passage.each_cons(2).with_index.flat_map do |(upper_x, lower_x), step|
          jogs.key?(step) ? [point(upper_x, jogs[step]), point(lower_x, jogs[step])] : []
        end

        if edge.reversed?
          simplify(child_end + jog_corners + [port])
        else
          simplify([port] + jog_corners + child_end.reverse).reverse
        end
      end

      # A self-reference's loop: out from the foreign key's row to the lane,
      # along it, and back in at the referenced row.
      def loop_line(relationship, stubs)
        from, to = stubs
        points = [point(from.side_x, from.y), point(from.lane_x, from.y),
                  point(to.lane_x, to.y), point(to.side_x, to.y)]
        IR::Layout::Line.new(relationship: relationship, points: simplify(points))
      end

      # Drops repeated points, and corners that aren't corners: a point in
      # the middle of a straight run.
      def simplify(points)
        points = points.chunk_while { |a, b| a == b }.map(&:first)
        return points if points.size < 3

        corners = points.each_cons(3).reject { |before, here, after| straight?(before, here, after) }
        [points.first, *corners.map { |_before, here, _after| here }, points.last]
      end

      def straight?(before, here, after)
        (before.x == here.x && here.x == after.x) || (before.y == here.y && here.y == after.y)
      end

      def point(x_position, y_position)
        IR::Layout::Point.new(x: x_position, y: y_position)
      end
    end
  end
end
