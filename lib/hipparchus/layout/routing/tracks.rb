# frozen_string_literal: true

module Hipparchus
  module Layout
    module Routing
      # Routing pass 3's core: puts one gap's jogs on as few tracks as
      # possible, where:
      #
      # - Jogs on one track must not overlap, not even at an end.
      # - Where a jog's upper vertical (coming down from the layer above)
      #   has the same x as another jog's lower vertical (going on down to
      #   the layer below), the first must be on a higher track. Otherwise
      #   the two verticals would run over each other between the tracks.
      #
      # This is the "constrained left-edge algorithm" from wiring circuit
      # boards. Fill one track at a time, top first: go through the jogs
      # from the leftmost left end, and put each one on the track if it
      # starts after the track's last jog ends and every jog that must be
      # above it is already on a higher track. Then do the next track with
      # whatever is left.
      #
      # Two jogs can each need to be above the other (one goes from x = 10
      # to 20 and the other from 20 to 10). No choice of tracks fixes that,
      # so when a track would get nothing, it takes the leftmost jog left
      # and the two verticals overlap a little.
      module Tracks
        module_function

        # @param jogs [Array<Array(Numeric, Numeric)>] each [upper_x, lower_x]
        # @return [Array<Integer>] the track of each jog, in the order given;
        #   0 is the top track
        def call(jogs)
          above = must_be_above(jogs)
          remaining = jogs.each_index.sort_by { |i| [jogs[i].min, jogs[i].max, i] }
          assigned = Array.new(jogs.size)
          track = 0
          until remaining.empty?
            placed = fill_track(jogs, remaining, above, assigned, track)
            if placed.empty?
              placed = [remaining.first]
              assigned[remaining.first] = track
            end
            remaining -= placed
            track += 1
          end
          assigned
        end

        # For each jog, the indexes of the jogs that must be on a higher
        # track: those whose upper vertical has this one's lower x.
        def must_be_above(jogs)
          by_upper_x = jogs.each_index.group_by { |i| jogs[i].first }
          jogs.each_with_index.map { |(_upper_x, lower_x), i| by_upper_x.fetch(lower_x, []) - [i] }
        end

        # Puts every jog it can on +track+, left to right, recording each in
        # +assigned+.
        #
        # @return [Array<Integer>] the indexes it placed
        def fill_track(jogs, remaining, above, assigned, track)
          track_end = -Float::INFINITY
          placed = []
          remaining.each do |i|
            next unless jogs[i].min > track_end
            next unless above[i].all? { |j| assigned[j] && assigned[j] < track }

            assigned[i] = track
            track_end = jogs[i].max
            placed << i
          end
          placed
        end
      end
    end
  end
end
