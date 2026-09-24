## [Unreleased]

- Schema extraction: `Hipparchus.extract` reads a live database into a
  database-agnostic intermediate representation (`Hipparchus::IR::Schema`).
  The caller supplies an ActiveRecord connection and the underlying raw driver
  connection; each extractor exposes a single `#call` method. PostgreSQL is the
  first supported adapter (tables, columns, comments, composite primary and
  foreign keys, referential actions, indexes).
- Cardinality inference: `Hipparchus.infer_cardinality` transforms a `Schema`
  into a copy with `relationships` populated, one `Hipparchus::IR::Relationship`
  per foreign key. Child-end cardinality is `:many` unless the foreign key's
  columns are covered by a unique constraint (a unique index or the primary
  key); parent-end cardinality is `:one` unless a foreign key column is
  nullable, in which case it's `:zero_or_one`. Composite keys, self-referential
  foreign keys, and multiple foreign keys between the same two tables all fall
  out of inferring per foreign key rather than per table pair.

## [0.1.0] - 2026-09-06

- Initial release
