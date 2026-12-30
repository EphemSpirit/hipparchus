# frozen_string_literal: true

module Hipparchus
  module Layout
    module Routing
      # Routing pass 1: gives every child end, and both ends of every
      # self-reference loop, a lane on one side of its box.
      #
      # A child end leaves its box on the side facing the next node along
      # its line. A loop takes whichever side has fewer lines leaving it.
      # Each line on a side gets its own lane, LANE_GAP apart, so no two
      # lines run on top of each other. Lanes are squeezed closer if needed
      # to fit in half the node gap, so they never meet the lanes of the
      # box next door.
      module Lanes
        # The preferred space between lanes beside a box.
        LANE_GAP = 8

        # A line asking for a lane on one side of a box. +key+ is the edge's
        # index in the graph, or the relationship itself for a loop. +rows+
        # holds the y of each row it leaves from (two for a loop), and
        # +direction+ is :up, :down or :loop.
        LaneRequest = Data.define(:key, :rows, :direction)

        # Where a line meets a box's side: at row height +y+, between the
        # box side (+side_x+) and the lane it turns in (+lane_x+).
        Stub = Data.define(:side_x, :lane_x, :y)

        module_function

        # @param graph [LayeredGraph]
        # @param frames [Hash{String => IR::Layout::Frame}]
        # @param centers [Hash{String, Placeholder => Numeric}]
        # @param loops [Array<IR::Relationship>] self-references in the group
        # @param node_gap [Numeric]
        # @return [Hash{Integer, IR::Relationship => Array<Stub>}] by edge
        #   index (one stub) or by self-referencing relationship (two stubs)
        def call(graph, frames, centers, loops, node_gap)
          requests = child_end_requests(graph, frames, centers)
          loops.each { |relationship| add_loop_request(relationship, frames, requests) }

          requests.each_with_object({}) do |((table_name, side), side_requests), stubs|
            assign(frames.fetch(table_name), side, order(side_requests), node_gap, stubs)
          end
        end

        # Each edge's child end asks for a lane on the side of its box that
        # faces the next node along the line.
        #
        # @return [Hash{Array(String, Symbol) => Array<LaneRequest>}] by
        #   table and side (:left or :right)
        def child_end_requests(graph, frames, centers)
          graph.edges.each_with_index.with_object({}) do |(edge, index), requests|
            chain = graph.chains[index]
            child = edge.relationship.from_table
            toward = edge.reversed? ? chain[1] : chain[-2]
            side = centers.fetch(toward) < centers.fetch(child) ? :left : :right
            (requests[[child, side]] ||= []) << LaneRequest.new(
              key: index,
              rows: [frames.fetch(child).row_y(edge.relationship.foreign_key.columns.first)],
              direction: edge.reversed? ? :down : :up
            )
          end
        end

        # A loop asks for a lane on its box's less busy side (right on a
        # tie), from the foreign key's row to the referenced row.
        def add_loop_request(relationship, frames, requests)
          table_name = relationship.from_table
          left_count, right_count = %i[left right].map { |side| requests.fetch([table_name, side], []).size }
          side = left_count < right_count ? :left : :right
          columns = [relationship.foreign_key.columns.first, relationship.foreign_key.primary_key.first]
          (requests[[table_name, side]] ||= []) << LaneRequest.new(
            key: relationship, rows: columns.map { |column| frames.fetch(table_name).row_y(column) }, direction: :loop
          )
        end

        # Orders a side's lanes from nearest the box outward, so that no line
        # leaving the box crosses another's lane:
        #
        # - Lines going up, from the top row down: a lower row's line passes
        #   under the higher rows' lanes, which have already turned up.
        # - Then lines going down, from the bottom row up, for the same reason.
        # - Then loops.
        #
        # Lines going up and down on the same side can still cross; that only
        # happens when cycle breaking flips an edge.
        def order(requests)
          ups, others = requests.partition { |request| request.direction == :up }
          downs, loops = others.partition { |request| request.direction == :down }
          ups.sort_by.with_index { |request, i| [request.rows.first, i] } +
            downs.sort_by.with_index { |request, i| [-request.rows.first, i] } +
            loops
        end

        # Puts the requests' lanes beside the box, LANE_GAP apart, or closer
        # if that's what fits in half of +node_gap+.
        def assign(frame, side, ordered, node_gap, stubs)
          side_x = side == :left ? frame.left : frame.right
          outward = side == :left ? -1 : 1
          step = [LANE_GAP, (node_gap / 2.0) / (ordered.size + 1)].min
          ordered.each_with_index do |request, i|
            lane_x = side_x + (outward * (i + 1) * step)
            stubs[request.key] = request.rows.map { |y| Stub.new(side_x: side_x, lane_x: lane_x, y: y) }
          end
        end
      end
    end
  end
end
