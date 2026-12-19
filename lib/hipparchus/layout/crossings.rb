# frozen_string_literal: true

module Hipparchus
  module Layout
    # Layout step 6: reorders the nodes (tables and placeholders) within each
    # layer so that fewer lines cross. Only the order inside layers changes;
    # every node stays in its layer and every edge keeps its ends.
    #
    # Two lines between the same pair of layers cross when their ends are in
    # opposite orders: one starts left of the other but ends right of it.
    # Finding the order with the fewest crossings is NP-hard, so this uses
    # the standard heuristic, the barycenter method:
    #
    # - Sweep down: for each layer below the top, score every node by the
    #   average position of its neighbors in the layer above, then sort the
    #   layer by score. Each node moves roughly under what it connects to.
    # - Sweep up: the same from the bottom, using neighbors in the layer below.
    # - Repeat for a few rounds, then keep whichever order -- the one given,
    #   or the one after any sweep -- has the fewest crossings. A sweep can
    #   make things worse, but keeping the best means the result never has
    #   more crossings than the order it was given.
    #
    # A node with no neighbors on the side being swept from keeps its own
    # position as its score, so it stays roughly where it was. Ties keep the
    # current order, so the result is deterministic.
    module Crossings
      ROUNDS = 4

      module_function

      # @param graph [LayeredGraph] from {Placeholders}
      # @return [LayeredGraph] the same graph with each layer reordered
      def call(graph)
        uppers, lowers = neighbors(graph.chains)
        candidates = [graph.layers, *sweeps(graph.layers, uppers, lowers)]
        # Fewest crossings wins; on a tie the earliest does, so the given
        # order is only replaced by a strictly better one.
        best = candidates.min_by.with_index { |layers, i| [count_in(layers, lowers), i] }
        graph.with(layers: best)
      end

      # The number of crossings in a graph's current order.
      #
      # @param graph [LayeredGraph]
      # @return [Integer]
      def count(graph)
        count_in(graph.layers, neighbors(graph.chains).last)
      end

      # For each node: the nodes it connects to in the layer above, and in the
      # layer below, once per edge. Every consecutive pair in a chain is one
      # piece of an edge between adjacent layers.
      #
      # @return [Array(Hash, Hash)] uppers and lowers, keyed by node
      def neighbors(chains)
        uppers = {}
        lowers = {}
        chains.each do |chain|
          chain.each_cons(2) do |upper, lower|
            (lowers[upper] ||= []) << lower
            (uppers[lower] ||= []) << upper
          end
        end
        [uppers, lowers]
      end

      # The order after every sweep: down, up, down, up... for ROUNDS rounds,
      # each sweep starting from the one before it.
      #
      # @return [Array<Array<Array>>] 2 * ROUNDS layer orders
      def sweeps(layers, uppers, lowers)
        Array.new(ROUNDS).flat_map do
          down = sweep_down(layers, uppers)
          layers = sweep_up(down, lowers)
          [down, layers]
        end
      end

      # Reorders every layer below the top by its neighbors above. Each layer
      # is scored against the already-reordered layer above it.
      def sweep_down(layers, uppers)
        layers.drop(1).each_with_object([layers.first]) do |layer, result|
          result << reorder(layer, result.last, uppers)
        end
      end

      # Reorders every layer above the bottom by its neighbors below.
      def sweep_up(layers, lowers)
        layers.reverse.drop(1).each_with_object([layers.last]) do |layer, result|
          result.unshift(reorder(layer, result.first, lowers))
        end
      end

      # Sorts +layer+ by each node's barycenter: the average position, in
      # +fixed_layer+, of its neighbors there. A node with no neighbors there
      # scores its own current position. Ties keep the current order.
      def reorder(layer, fixed_layer, neighbors_of)
        position = fixed_layer.each_with_index.to_h
        layer.each_with_index.sort_by do |node, i|
          linked = neighbors_of.fetch(node, [])
          score = linked.empty? ? i : linked.sum { |neighbor| position[neighbor] }.fdiv(linked.size)
          [score, i]
        end.map(&:first)
      end

      # Total crossings over every pair of adjacent layers.
      def count_in(layers, lowers)
        layers.each_cons(2).sum { |top, bottom| count_between(top, bottom, lowers) }
      end

      # Crossings between two adjacent layers, by the method of Barth, Juenger
      # and Mutzel ("Simple and Efficient Bilayer Cross Counting", 2002).
      #
      # Two pieces of edge cross when their top ends and bottom ends are in
      # opposite orders; pieces that share an end don't cross. List the
      # pieces sorted by top end, then by bottom end. Now a crossing is
      # exactly a pair whose bottom ends come out of order in that list: an
      # earlier piece ending further right than a later one. So the answer is
      # the number of such out-of-order pairs ("inversions") among the bottom
      # ends. Sorting by bottom end within the same top end keeps pieces that
      # share a top end from counting, and the strict comparison keeps pieces
      # that share a bottom end from counting.
      def count_between(top, bottom, lowers)
        top_position = top.each_with_index.to_h
        bottom_position = bottom.each_with_index.to_h
        pieces = top.flat_map do |node|
          lowers.fetch(node, []).map { |lower| [top_position[node], bottom_position[lower]] }
        end
        inversions(pieces.sort.map(&:last), bottom.size)
      end

      # The number of pairs i < j with positions[i] > positions[j], for
      # positions in 0...size, in O(n log size).
      #
      # It keeps an "accumulator tree": a complete binary tree stored in an
      # array (children of node n at 2n + 1 and 2n + 2) whose leaves are the
      # positions 0...size, left to right, and where every node counts the
      # positions seen so far under it. For each new position, it walks from
      # that leaf up to the root, adding one to every node on the way. Each
      # time the walk comes up from a left child, the right sibling holds
      # positions already seen that lie further right -- exactly the earlier
      # pieces this one crosses.
      def inversions(positions, size)
        first_leaf = 1
        first_leaf *= 2 while first_leaf < size
        tree = Array.new((2 * first_leaf) - 1, 0)
        first_leaf -= 1

        positions.sum do |position|
          node = position + first_leaf
          tree[node] += 1
          crossed = 0
          while node.positive?
            crossed += tree[node + 1] if node.odd? # a left child: add its right sibling
            node = (node - 1) / 2
            tree[node] += 1
          end
          crossed
        end
      end
    end
  end
end
