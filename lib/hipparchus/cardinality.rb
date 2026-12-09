# frozen_string_literal: true

module Hipparchus
  # Infers ERD cardinality for every foreign key in a schema.
  #
  # This is a transform stage: it consumes an {IR::Schema} produced by
  # extraction and returns a copy with +relationships+ populated, one
  # {IR::Relationship} per foreign key. A foreign key's own columns, together
  # with its owning table's columns and indexes, are everything the inference
  # needs -- it never has to look at the referenced table.
  #
  # Composite keys, self-references, and multiple foreign keys between the
  # same two tables all just work: each foreign key is handled entirely on
  # its own, keyed by its (ordered) column set and carrying its own
  # constraint name, so nothing is reconciled across foreign keys.
  #
  # Child end (the table the foreign key lives on): +:many+ by default,
  # +:one+ when the FK's columns are covered by a unique constraint -- some
  # unique, whole-table (non-partial) index, or the primary key, whose
  # columns are a subset of the FK's columns. A subset is enough: uniqueness
  # over fewer columns forces uniqueness over any superset of them for the
  # same row.
  #
  # Parent end (the referenced table): +:one+ when every FK column is
  # +NOT NULL+, +:zero_or_one+ when any of them is nullable -- matching
  # Postgres' default MATCH SIMPLE behavior, where a NULL in any column means
  # the constraint isn't enforced for that row at all.
  module Cardinality
    module_function

    # @param schema [IR::Schema]
    # @return [IR::Schema] a copy with +relationships+ populated
    def call(schema)
      schema.with(relationships: schema.tables.flat_map { |table| relationships_for(table) })
    end

    # @param table [IR::Table]
    # @return [Array<IR::Relationship>]
    def relationships_for(table)
      table.foreign_keys.map do |foreign_key|
        IR::Relationship.new(
          foreign_key: foreign_key,
          from_table: table.qualified_name,
          to_table: foreign_key.qualified_to,
          parent_cardinality: parent_cardinality(table, foreign_key),
          child_cardinality: child_cardinality(table, foreign_key)
        )
      end
    end

    def parent_cardinality(table, foreign_key)
      nullable = foreign_key.columns.any? { |name| table.column(name).nil? || table.column(name).null }
      nullable ? :zero_or_one : :one
    end

    def child_cardinality(table, foreign_key)
      unique_column_sets = table.indexes.filter_map { |idx| idx.columns if idx.unique && idx.where.nil? }
      unique_column_sets << table.primary_key unless table.primary_key.empty?

      covered = unique_column_sets.any? { |cols| (cols - foreign_key.columns).empty? }
      covered ? :one : :many
    end
  end
end
