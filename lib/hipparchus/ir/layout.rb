# frozen_string_literal: true

module Hipparchus
  module IR
    # Value types produced by the layout stage and consumed by renderers.
    # Renderers draw exactly what these describe and make no placement
    # decisions of their own.
    #
    # All lengths are in abstract layout units (1 unit = 1pt in PDF, 1px in
    # SVG). Every offset inside a {Box} is relative to the box's own top-left
    # corner; where the box itself sits on the page is decided by a later step.
    module Layout
      # A table drawn as a box: a header holding the table name, then one
      # {Row} per column.
      #
      # @!attribute table
      #   @return [String] qualified table name (matches {Table#qualified_name})
      # @!attribute width
      #   @return [Numeric]
      # @!attribute height
      #   @return [Numeric]
      # @!attribute header_height
      #   @return [Numeric] height of the header band, measured from the box top
      # @!attribute type_offset
      #   @return [Numeric] x offset where every row's type text starts
      # @!attribute rows
      #   @return [Array<Row>] in column ordinal order
      Box = Data.define(:table, :width, :height, :header_height, :type_offset, :rows) do
        # @param column [String]
        # @return [Row, nil]
        def row(column)
          rows.find { |r| r.column == column }
        end
      end

      # One column's line inside a {Box}. Edges attach to rows, so a foreign
      # key's line can point at the exact column it lives on.
      #
      # @!attribute column
      #   @return [String] column name (also the text drawn at the left)
      # @!attribute type
      #   @return [String] type text drawn at {Box#type_offset}
      # @!attribute top
      #   @return [Numeric] y offset of the row's top edge
      # @!attribute height
      #   @return [Numeric]
      Row = Data.define(:column, :type, :top, :height) do
        # @return [Numeric] y offset of the row's vertical center (where edges attach)
        def middle
          top + (height / 2.0)
        end
      end
    end
  end
end
