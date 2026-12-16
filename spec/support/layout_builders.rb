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
  end
end

RSpec.configure do |config|
  config.include HipparchusTest::LayoutBuilders
end
