# frozen_string_literal: true

module Hipparchus
  module Layout
    module Routing
      # Routing pass 2: gives every parent end a port on its box's bottom
      # edge, or its top edge if cycle breaking flipped the edge.
      #
      # The ports on one edge of a box are spread evenly along it, sorted by
      # the x each line arrives from (the lane or placeholder in the next
      # layer), so lines going into the same edge don't cross each other.
      module Ports
        module_function

        # @param graph [LayeredGraph]
        # @param frames [Hash{String => IR::Layout::Frame}]
        # @param centers [Hash{String, Placeholder => Numeric}]
        # @param stubs [Hash{Integer => Array<Lanes::Stub>}] from {Lanes}
        # @return [Hash{Integer => IR::Layout::Point}] by edge index
        def call(graph, frames, centers, stubs)
          arrivals(graph, centers, stubs).each_with_object({}) do |((table_name, edge_side), arriving), ports|
            spread(frames.fetch(table_name), edge_side, arriving, ports)
          end
        end

        # Which lines arrive at each edge of each parent box, and from what x.
        #
        # @return [Hash{Array(String, Symbol) => Array<Array(Numeric, Integer)>}]
        #   by table and edge (:top or :bottom): [arriving x, edge index] pairs
        def arrivals(graph, centers, stubs)
          graph.edges.each_with_index.with_object({}) do |(edge, index), by_box_edge|
            chain = graph.chains[index]
            from = edge.reversed? ? chain[-2] : chain[1]
            from_x = from.is_a?(Placeholder) ? centers.fetch(from) : stubs.fetch(index).first.lane_x
            box_edge = edge.reversed? ? :top : :bottom
            (by_box_edge[[edge.relationship.to_table, box_edge]] ||= []) << [from_x, index]
          end
        end

        # Spreads one box edge's ports evenly, in order of arriving x.
        def spread(frame, edge_side, arriving, ports)
          y = edge_side == :top ? frame.top : frame.bottom
          arriving.sort.each_with_index do |(_from_x, index), i|
            x = frame.left + (frame.box.width * (i + 1) / (arriving.size + 1.0))
            ports[index] = IR::Layout::Point.new(x: x, y: y)
          end
        end
      end
    end
  end
end
