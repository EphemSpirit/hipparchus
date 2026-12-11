# frozen_string_literal: true

module Hipparchus
  module Layout
    # Layout step 2: splits the tables into connected components -- groups of
    # tables linked to each other, directly or indirectly, by relationships.
    # No relationship crosses from one group to another, so later steps can
    # lay each group out on its own and then place the groups side by side.
    #
    # Direction doesn't matter here: a relationship links its two tables
    # whichever way the foreign key points. A table with no relationships to
    # any other table is a group of its own.
    #
    # Works from +schema.relationships+, so the {Hipparchus::Cardinality}
    # stage must have run first; on a schema without relationships every
    # table comes back alone.
    #
    # The result is deterministic, so the same schema always yields the same
    # diagram: larger groups come first; groups of equal size keep the order
    # of their first table in the schema; tables inside a group keep schema
    # order.
    module Components
      module_function

      # @param schema [IR::Schema] with relationships populated
      # @return [Array<Array<String>>] qualified table names, one array per group
      def call(schema)
        names = schema.tables.map(&:qualified_name)
        neighbors = adjacency(names, schema.relationships)
        position = names.each_with_index.to_h

        visited = {}
        groups = names.filter_map do |table_name|
          next if visited[table_name]

          reachable_from(table_name, neighbors, visited).sort_by { |member| position[member] }
        end

        groups.each_with_index.sort_by { |group, i| [-group.size, i] }.map(&:first)
      end

      # Undirected neighbor lists, one per table. A self-reference links a
      # table to nothing new, so it's skipped. So is a relationship pointing
      # at a table missing from the schema: there will be no box to draw it
      # to.
      #
      # @return [Hash{String => Array<String>}]
      def adjacency(table_names, relationships)
        neighbors = table_names.to_h { |name| [name, []] }
        relationships.each do |rel|
          next if rel.from_table == rel.to_table
          next unless neighbors.key?(rel.from_table) && neighbors.key?(rel.to_table)

          neighbors[rel.from_table] << rel.to_table
          neighbors[rel.to_table] << rel.from_table
        end
        neighbors
      end

      # Every table reachable from +start+, found with an iterative
      # depth-first search. Marks each one in +visited+ so the caller never
      # starts a new group from a table that's already in one.
      #
      # @return [Array<String>] in visit order
      def reachable_from(table_name, neighbors, visited)
        visited[table_name] = true
        stack = [table_name]
        found = []
        until stack.empty?
          name = stack.pop
          found << name
          neighbors[name].each do |neighbor|
            next if visited[neighbor]

            visited[neighbor] = true
            stack << neighbor
          end
        end
        found
      end
    end
  end
end
