# frozen_string_literal: true

module HipparchusTest
  # Short builders for layout values, available in every spec. Builds on
  # {IRBuilders}.
  module LayoutBuilders
    # An edge placing +upper+ above +lower+, as an unflipped parent -> child
    # edge from Cycles would.
    def edge(upper, lower)
      Hipparchus::Layout::DirectedEdge.new(relationship: relationship(lower, upper), upper: upper, lower: lower)
    end

    # A table's box with just a size, for specs that only place boxes.
    def box(table_name, width, height)
      Hipparchus::IR::Layout::Box.new(
        table: table_name, width: width, height: height, header_height: 0, type_offset: 0, rows: []
      )
    end

    # A sized-only box at a position.
    def frame(table_name, width, height, left: 0, top: 0)
      box = box(table_name, width, height)
      Hipparchus::IR::Layout::Frame.new(box: box, left: left, top: top)
    end
  end
end

RSpec.configure do |config|
  config.include HipparchusTest::LayoutBuilders
end
