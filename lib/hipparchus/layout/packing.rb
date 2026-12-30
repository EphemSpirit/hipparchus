# frozen_string_literal: true

module Hipparchus
  module Layout
    # Layout step 9: puts the separately laid out groups together into one
    # {IR::Layout::Diagram}. Until now every group has its own (0, 0) at its
    # top-left corner, so drawn as they are, they would all sit on top of
    # each other.
    #
    # Groups are packed onto shelves, the way you'd fill a bookcase: left to
    # right along a shelf until the next group won't fit, then onto a new
    # shelf below the tallest group on the last one.
    #
    #   +--------------+  +------+  +-----+
    #   |              |  |      |  |     |    <- shelf 1
    #   |  big group   |  +------+  +-----+
    #   |              |
    #   +--------------+
    #
    #   +---+ +---+ +---+ +---+ +---+          <- shelf 2: the lone tables
    #   +---+ +---+ +---+ +---+ +---+
    #
    # Groups go in the order they're given. {Components} puts the biggest
    # first and the lone tables last, so the connected groups lead and the
    # lone tables end up in rows at the bottom, like a grid.
    #
    # How long a shelf may be decides the diagram's shape: short shelves
    # make it tall and narrow, long ones short and wide. Packing tries each
    # length that fits one more group on the first shelf than the last did,
    # and keeps the one that comes out closest to the shape of a landscape
    # page (see {ASPECT_RATIO}). A shelf is never shorter than the widest group.
    module Packing
      # The width-to-height shape packing aims for: that of an A4 page on
      # its side.
      ASPECT_RATIO = Math.sqrt(2)

      # The rectangle around everything a group draws, in the group's own
      # coordinates. Usually it's the group's boxes, but a line can reach
      # past them: a loop's lane sticks out of its box's side.
      Bounds = Data.define(:left, :top, :right, :bottom) do
        def width
          right - left
        end

        def height
          bottom - top
        end
      end

      module_function

      # @param groups [Array<RoutedGroup>] in the order to pack them
      # @param spacing [Spacing] its +group_gap+ is the space between groups
      # @return [IR::Layout::Diagram]
      def call(groups, spacing: Spacing.new)
        return IR::Layout::Diagram.new(frames: [], lines: [], width: 0, height: 0) if groups.empty?

        bounds = groups.map { |group| bounds_of(group) }
        corners = best_shelving(bounds, spacing.group_gap)

        moved = groups.zip(bounds, corners).map do |group, group_bounds, (left, top)|
          move(group, left - group_bounds.left, top - group_bounds.top)
        end
        diagram_for(moved, bounds, corners)
      end

      # @return [Bounds]
      def bounds_of(group)
        points = group.lines.flat_map(&:points)
        x_positions = group.frames.flat_map { |frame| [frame.left, frame.right] } + points.map(&:x)
        y_positions = group.frames.flat_map { |frame| [frame.top, frame.bottom] } + points.map(&:y)
        Bounds.new(left: x_positions.min, top: y_positions.min, right: x_positions.max, bottom: y_positions.max)
      end

      # Shelves the groups at every candidate length ({shelf_lengths}) and
      # keeps the most page-shaped result. On a tie, the shorter length wins.
      #
      # @param bounds [Array<Bounds>]
      # @return [Array<Array(Numeric, Numeric)>] one [left, top] per group
      def best_shelving(bounds, gap)
        shelvings = shelf_lengths(bounds, gap).map { |length| shelve(bounds, gap, length) }
        shelvings.min_by { |corners| off_shape(bounds, corners) }
      end

      # The shelf lengths worth trying: the widest group, and the length that
      # holds just the first group, the first two, the first three, and so on.
      # A length in between would shelve the groups exactly like the next
      # shorter one.
      def shelf_lengths(bounds, gap)
        widest = bounds.map(&:width).max
        reach = -gap
        prefixes = bounds.map { |group_bounds| reach += gap + group_bounds.width }
        ([widest] + prefixes).select { |length| length >= widest }.uniq
      end

      # Where each group's top-left corner goes: left to right along a shelf,
      # and onto a new shelf when the next group would reach past +length+.
      #
      # @return [Array<Array(Numeric, Numeric)>] one [left, top] per group
      def shelve(bounds, gap, length)
        left = top = shelf_height = 0

        bounds.map do |group_bounds|
          if left.positive? && left + group_bounds.width > length
            top += shelf_height + gap
            left = shelf_height = 0
          end

          corner = [left, top]
          left += group_bounds.width + gap
          shelf_height = [shelf_height, group_bounds.height].max
          corner
        end
      end

      # How far a shelving's shape is from ASPECT_RATIO, measured as a ratio
      # so that twice too wide and twice too tall count the same.
      def off_shape(bounds, corners)
        width, height = extent(bounds, corners)
        (Math.log(width.to_f / height) - Math.log(ASPECT_RATIO)).abs
      end

      # @return [Array(Numeric, Numeric)] the width and height of the groups
      #   once they're at their corners
      def extent(bounds, corners)
        placed = bounds.zip(corners)
        [placed.map { |group_bounds, (left, _top)| left + group_bounds.width }.max,
         placed.map { |group_bounds, (_left, top)| top + group_bounds.height }.max]
      end

      # A group with every frame and line point shifted right by +shift_x+
      # and down by +shift_y+.
      #
      # @return [RoutedGroup]
      def move(group, shift_x, shift_y)
        frames = group.frames.map { |frame| frame.with(left: frame.left + shift_x, top: frame.top + shift_y) }
        lines = group.lines.map do |line|
          line.with(points: line.points.map { |point| point.with(x: point.x + shift_x, y: point.y + shift_y) })
        end
        RoutedGroup.new(frames: frames, lines: lines)
      end

      def diagram_for(moved, bounds, corners)
        width, height = extent(bounds, corners)
        IR::Layout::Diagram.new(
          frames: moved.flat_map(&:frames), lines: moved.flat_map(&:lines), width: width, height: height
        )
      end
    end
  end
end
