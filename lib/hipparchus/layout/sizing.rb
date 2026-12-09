# frozen_string_literal: true

module Hipparchus
  module Layout
    # Layout step 1: measures every table's box. Nothing is positioned yet;
    # each {IR::Layout::Box} knows only its own size and where its rows sit
    # inside it.
    #
    # A box looks like this (all text in a monospace font):
    #
    #   +--------------------------------+  -+
    #   |  public.users                  |   | header_height
    #   +--------------------------------+  -+   (padding_y + line + padding_y)
    #   |                                |   padding_y
    #   |  id      bigint                |   one line_height per row
    #   |  email   character varying     |
    #   |                                |   padding_y
    #   +--------------------------------+
    #    ^ padding_x    ^ type_offset   ^ padding_x
    #
    # Width is the wider of the header text and the widest row (name column +
    # column_gap + type column), plus padding on both sides. A table with no
    # columns is just its header.
    module Sizing
      module_function

      # @param schema [IR::Schema]
      # @param metrics [Metrics]
      # @return [Array<IR::Layout::Box>] one per table, in schema table order
      def call(schema, metrics: Metrics.new)
        schema.tables.map { |table| box_for(table, metrics) }
      end

      # @param table [IR::Table]
      # @param metrics [Metrics]
      # @return [IR::Layout::Box]
      def box_for(table, metrics)
        header_height = metrics.line_height + (2 * metrics.padding_y)
        name_width = widest(table.columns.map(&:name), metrics)

        IR::Layout::Box.new(
          table: table.qualified_name,
          width: content_width(table, name_width, metrics) + (2 * metrics.padding_x),
          height: header_height + body_height(table, metrics),
          header_height: header_height,
          type_offset: metrics.padding_x + name_width + metrics.column_gap,
          rows: rows_for(table, header_height, metrics)
        )
      end

      # The wider of the header text and the widest row (name + gap + type).
      def content_width(table, name_width, metrics)
        header_width = metrics.text_width(table.qualified_name)
        return header_width if table.columns.empty?

        type_width = widest(table.columns.map(&:sql_type), metrics)
        [header_width, name_width + metrics.column_gap + type_width].max
      end

      def rows_for(table, header_height, metrics)
        first_top = header_height + metrics.padding_y
        table.columns.each_with_index.map do |column, i|
          IR::Layout::Row.new(
            column: column.name,
            type: column.sql_type,
            top: first_top + (i * metrics.line_height),
            height: metrics.line_height
          )
        end
      end

      def body_height(table, metrics)
        return 0 if table.columns.empty?

        (table.columns.size * metrics.line_height) + (2 * metrics.padding_y)
      end

      def widest(texts, metrics)
        texts.map { |text| metrics.text_width(text) }.max || 0
      end
    end
  end
end
