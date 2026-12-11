# frozen_string_literal: true

module HipparchusTest
  # Short builders for IR values, available in every spec. Each fills in
  # defaults for everything but the name; pass keywords to override any
  # attribute.
  #
  # Tables are unqualified by default (schema: nil), so their qualified name
  # is just the bare name. Pass schema: "public" where qualification matters.
  module IRBuilders
    def column(name, **overrides)
      Hipparchus::IR::Column.new(
        **{ name: name, type: :integer, sql_type: "bigint", null: false, default: nil,
            primary_key: false, comment: nil, position: 1 }.merge(overrides)
      )
    end

    def table(name, **overrides)
      Hipparchus::IR::Table.new(
        **{ name: name, schema: nil, comment: nil, columns: [],
            primary_key: [], foreign_keys: [], indexes: [] }.merge(overrides)
      )
    end

    def schema(*tables, relationships: [])
      Hipparchus::IR::Schema.new(
        adapter: "postgresql", database: "app", tables: tables,
        extracted_at: Time.now, relationships: relationships
      )
    end

    # A relationship from the child table +from+ to the parent table +to+,
    # as if inferred from a single-column foreign key named +from_to_fk+.
    def relationship(from, to, **overrides)
      fk = Hipparchus::IR::ForeignKey.new(
        name: "#{from}_#{to}_fk", columns: ["#{to}_id"], to_table: to, to_schema: nil,
        primary_key: %w[id], on_delete: nil, on_update: nil
      )
      Hipparchus::IR::Relationship.new(
        **{ foreign_key: fk, from_table: from, to_table: to,
            parent_cardinality: :one, child_cardinality: :many }.merge(overrides)
      )
    end
  end
end

RSpec.configure do |config|
  config.include HipparchusTest::IRBuilders
end
