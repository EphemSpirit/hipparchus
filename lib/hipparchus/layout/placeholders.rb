# frozen_string_literal: true

module Hipparchus
  module Layout
    # Layout step 5: breaks every edge that skips layers into one-layer
    # pieces, by putting a {Placeholder} in each layer it passes through.
    #
    #   layer 0   users              users
    #               |                  |
    #   layer 1     |       ->         * (placeholder)
    #               |                  |
    #   layer 2   items              items
    #
    # Afterwards every edge connects adjacent layers only. That's what the
    # next steps need: crossing reduction compares the order of neighbouring
    # layers, so a long edge has to show up in each layer it crosses; and
    # routing runs the line through the spot each placeholder ends up in,
    # rather than straight across whatever tables sit in between.
    #
    # Placeholders go at the end of their layer, in edge order. That's only
    # a starting order; crossing reduction moves them.
    module Placeholders
      module_function

      # @param layers [Array<Array<String>>] a group's layers, from {Layers}
      # @param edges [Array<DirectedEdge>] that group's edges, from {Cycles}
      # @return [LayeredGraph]
      # @raise [ArgumentError] if an edge's upper table isn't in a higher
      #   layer than its lower table
      def call(layers, edges)
        layer_of = {}
        layers.each_with_index { |layer, i| layer.each { |table_name| layer_of[table_name] = i } }

        layers = layers.map(&:dup)
        chains = edges.each_with_index.map do |edge, i|
          top = layer_of.fetch(edge.upper)
          bottom = layer_of.fetch(edge.lower)
          raise ArgumentError, "#{edge.upper} is not above #{edge.lower}" unless top < bottom

          placeholders = ((top + 1)...bottom).map { |layer| Placeholder.new(edge: i, layer: layer) }
          placeholders.each { |placeholder| layers[placeholder.layer] << placeholder }
          [edge.upper, *placeholders, edge.lower]
        end

        LayeredGraph.new(layers: layers, edges: edges, chains: chains)
      end
    end
  end
end
