# frozen_string_literal: true

module Hipparchus
  module Layout
    # Layout step 3: gives each relationship in a group a direction for
    # layering, flipping just enough of them that no cycle remains.
    #
    # Layering puts parents above children, which only works if following
    # parent -> child never leads back to where it started. Foreign keys can
    # form cycles (users -> organizations -> users, or longer loops), so this
    # step picks some edges in each cycle and points them child -> parent
    # instead. The result is a directed acyclic graph.
    #
    # It runs a depth-first search along parent -> child edges. An edge that
    # leads back to a table still on the search path (a "back edge") closes a
    # cycle, so it's the one flipped. Flipping every back edge is a standard
    # result that always leaves an acyclic graph, and a schema without cycles
    # has no back edges, so nothing in it is flipped.
    #
    # Which edge of a cycle gets flipped depends on where the search starts:
    # it starts from tables in group order (schema order) and follows edges
    # in relationship order, so the result is deterministic.
    #
    # Self-references are left out: a table can't sit above itself, and the
    # router will draw them as loops. Relationships with a table outside the
    # group are left out too.
    module Cycles
      module_function

      # @param group [Array<String>] one group's qualified table names, from {Components}
      # @param relationships [Array<IR::Relationship>]
      # @return [Array<DirectedEdge>] one per relationship inside the group, in
      #   the order of +relationships+
      def call(group, relationships)
        internal = internal_relationships(group, relationships)

        children = group.to_h { |table_name| [table_name, []] }
        internal.each_with_index { |relationship, i| children[relationship.to_table] << i }

        edges = Array.new(internal.size)
        state = {}
        group.each do |table_name|
          search(table_name, internal, children, state, edges) unless state[table_name]
        end
        edges
      end

      # The relationships between two different tables of the group.
      def internal_relationships(group, relationships)
        members = group.to_h { |table_name| [table_name, true] }
        relationships.select do |relationship|
          relationship.from_table != relationship.to_table &&
            members.key?(relationship.from_table) && members.key?(relationship.to_table)
        end
      end

      # Iterative depth-first search from +root+, filling in +edges+ (indexed
      # like +relationships+) as each edge is seen. Every edge is seen exactly
      # once: when the search is at its parent table.
      #
      # +state+ marks a table +:active+ while it's on the search path and
      # +:done+ once everything below it has been searched.
      def search(root, relationships, children, state, edges)
        state[root] = :active
        stack = [[root, 0]] # [table, index of the next child edge to follow]
        until stack.empty?
          table_name, next_index = stack.last
          i = children[table_name][next_index]
          if i.nil?
            state[table_name] = :done
            stack.pop
            next
          end

          stack.last[1] += 1
          child = relationships[i].from_table
          edges[i] = direct(relationships[i], table_name, child, state)
          if state[child].nil?
            state[child] = :active
            stack.push([child, 0])
          end
        end
      end

      # A child still on the search path means this edge closes a cycle: flip it.
      def direct(relationship, parent, child, state)
        if state[child] == :active
          DirectedEdge.new(relationship: relationship, upper: child, lower: parent)
        else
          DirectedEdge.new(relationship: relationship, upper: parent, lower: child)
        end
      end
    end
  end
end
