# frozen_string_literal: true

module Hipparchus
  module Layout
    # Layout step 4: puts each table of a group into a layer (a horizontal
    # row of the diagram), so that every edge's +upper+ table sits in a
    # higher layer than its +lower+ table. Layer 0 is the top.
    #
    # Uses longest-path layering, top-down: a table with nothing above it
    # goes in layer 0, and every other table goes one layer below the lowest
    # of the tables above it. Put another way, a table's layer is the length
    # of the longest chain of edges leading down to it. That uses as few
    # layers as possible, and it's exact and cheap to compute.
    #
    # To compute it, tables are visited in topological order -- each one
    # only after every table above it -- using Kahn's algorithm: start with
    # the tables nothing points down to, and release each lower table once
    # all of its upper tables have been visited. By the time a table is
    # visited, its layer is final.
    #
    # That alone puts every table with nothing above it (a root) in layer 0,
    # even when its only child is far below -- typical of lookup tables like
    # +products+ or +countries+. So afterwards each root moves down to just
    # above its highest child. A root has no edges coming into it from above,
    # so moving it down only shortens its edges.
    #
    # The edges must have no cycle (they come from {Cycles}); if they do,
    # some tables can never be released, and this raises.
    module Layers
      module_function

      # @param group [Array<String>] one group's qualified table names
      # @param edges [Array<DirectedEdge>] that group's edges, from {Cycles}
      # @return [Array<Array<String>>] the layers, top to bottom; tables
      #   within a layer keep group order
      # @raise [ArgumentError] if the edges contain a cycle
      def call(group, edges)
        layer_of = pull_roots_down(group, edges, longest_paths(group, edges))
        group.group_by { |table_name| layer_of[table_name] }.sort.map(&:last)
      end

      # @return [Hash{String => Integer}] each table's layer
      def longest_paths(group, edges)
        lowers, uppers_left = index(group, edges)
        layer_of = group.to_h { |table_name| [table_name, 0] }
        ready = group.select { |table_name| uppers_left[table_name].zero? }

        visited = 0
        until ready.empty?
          table_name = ready.shift
          visited += 1
          lowers[table_name].each do |lower|
            layer_of[lower] = [layer_of[lower], layer_of[table_name] + 1].max
            uppers_left[lower] -= 1
            ready << lower if uppers_left[lower].zero?
          end
        end
        raise ArgumentError, "edges contain a cycle; break cycles first" if visited < group.size

        layer_of
      end

      # Moves each root that has children to the layer just above the highest
      # of them. Children are never roots, so their layers don't change here.
      #
      # @return [Hash{String => Integer}] a new layer assignment
      def pull_roots_down(group, edges, layer_of)
        lowers, uppers_left = index(group, edges)
        group.each_with_object(layer_of.dup) do |table_name, result|
          next unless uppers_left[table_name].zero? && lowers[table_name].any?

          result[table_name] = lowers[table_name].map { |lower| layer_of[lower] }.min - 1
        end
      end

      # For each table: the tables directly below it (once per edge), and how
      # many edges come down into it from above.
      def index(group, edges)
        lowers = group.to_h { |table_name| [table_name, []] }
        uppers_left = group.to_h { |table_name| [table_name, 0] }
        edges.each do |edge|
          lowers[edge.upper] << edge.lower
          uppers_left[edge.lower] += 1
        end
        [lowers, uppers_left]
      end
    end
  end
end
