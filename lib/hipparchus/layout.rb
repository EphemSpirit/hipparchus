# frozen_string_literal: true

module Hipparchus
  # The layout stage: turns a cardinality-annotated {IR::Schema} into
  # positioned geometry ({IR::Layout}) for renderers to draw. Implemented in
  # pure Ruby, as a sequence of small steps; each step is its own module with
  # a single +call+.
  module Layout
    # Text and spacing measurements that box sizing depends on.
    #
    # Text is measured as +characters * char_width+, which is exact only for
    # a monospace font, so renderers must draw table text in one. The
    # defaults match Courier at 12pt (every glyph is 0.6em wide), which Prawn
    # ships built in and SVG viewers can request as +monospace+.
    #
    # @!attribute char_width   [Numeric] advance width of one character
    # @!attribute line_height  [Numeric] height of one line of text (header or row)
    # @!attribute padding_x    [Numeric] space between the box's sides and its text
    # @!attribute padding_y    [Numeric] space above and below the header text, and
    #   above the first row and below the last row
    # @!attribute column_gap   [Numeric] space between the column-name and type texts
    Metrics = Data.define(:char_width, :line_height, :padding_x, :padding_y, :column_gap) do
      def initialize(char_width: 7.2, line_height: 18, padding_x: 8, padding_y: 4, column_gap: 16)
        super
      end

      # @param text [String]
      # @return [Numeric]
      def text_width(text)
        text.length * char_width
      end
    end

    # A relationship given a direction for layering: +upper+ goes in a layer
    # above +lower+. Normally the parent (referenced) table is upper and the
    # child is lower; when cycle breaking flips one, that's reversed. Only the
    # layering uses the direction -- the line is still drawn between the
    # relationship's real tables, with its real cardinalities.
    #
    # @!attribute relationship  [IR::Relationship]
    # @!attribute upper         [String] qualified table name
    # @!attribute lower         [String] qualified table name
    DirectedEdge = Data.define(:relationship, :upper, :lower) do
      # @return [Boolean] whether the child table was placed above its parent
      def reversed?
        upper == relationship.from_table
      end
    end

    # A point where a long edge crosses a layer it has no table in. Layout
    # treats it as a tiny node, so crossing reduction can untangle long edges
    # like short ones and routing can run the line through the gap it's given.
    #
    # @!attribute edge   [Integer] index of the edge it belongs to, in {LayeredGraph#edges}
    # @!attribute layer  [Integer] the layer it sits in
    Placeholder = Data.define(:edge, :layer)

    # A group's tables arranged in layers, with every edge spanning exactly
    # one layer: an edge that skips layers runs through one {Placeholder} per
    # layer it skips.
    #
    # @!attribute layers
    #   @return [Array<Array<String, Placeholder>>] top to bottom; each holds
    #     table names and placeholders
    # @!attribute edges
    #   @return [Array<DirectedEdge>]
    # @!attribute chains
    #   @return [Array<Array<String, Placeholder>>] one per edge, in the same
    #     order: the nodes the edge passes through, from its upper table down
    #     to its lower table, one per layer
    LayeredGraph = Data.define(:layers, :edges, :chains)

    # Space left between things when positions are assigned.
    #
    # @!attribute node_gap   [Numeric] horizontal space between neighboring
    #   nodes in a layer (boxes or placeholders)
    # @!attribute layer_gap  [Numeric] vertical space between one layer's
    #   tallest box and the next layer; edges are routed through it
    Spacing = Data.define(:node_gap, :layer_gap) do
      def initialize(node_gap: 40, layer_gap: 80)
        super
      end
    end

    # Where everything in one group sits, with the group's top-left corner
    # at (0, 0). Placeholders are points: they take no width.
    #
    # @!attribute graph          [LayeredGraph]
    # @!attribute horizontal_center [Hash{String, Placeholder => Numeric}] each
    #   node's horizontal center
    # @!attribute layer_tops     [Array<Numeric>] each layer's top edge; every
    #   box in a layer is aligned to it
    # @!attribute layer_heights  [Array<Numeric>] each layer's tallest box
    # @!attribute width          [Numeric] the group's overall width
    # @!attribute height         [Numeric] the group's overall height
    Placement = Data.define(:graph, :horizontal_center, :layer_tops, :layer_heights, :width, :height)

    # A table's box where {Coordinates} placed it, relative to its group's
    # top-left corner like the {Placement}.
    #
    # @!attribute box   [IR::Layout::Box]
    # @!attribute left  [Numeric] x of the box's left edge
    # @!attribute top   [Numeric] y of the box's top edge
    Frame = Data.define(:box, :left, :top) do
      def right
        left + box.width
      end

      def bottom
        top + box.height
      end

      def center
        left + (box.width / 2.0)
      end

      # The y of a column's row middle. A column without a row (or a box
      # with no rows) falls back to the middle of the header.
      def row_y(column)
        row = box.row(column)
        top + (row ? row.middle : box.header_height / 2.0)
      end
    end
  end
end
