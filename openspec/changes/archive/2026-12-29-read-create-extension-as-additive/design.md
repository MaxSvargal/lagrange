## Context

`Lagrange.Platform.MigrationClassifier.sql_category/1` answers
`:additive` for `CREATE [UNIQUE] INDEX` and `:unclassifiable` for every
other literal statement. Both `mix lagrange.migrations.check` and the
publish migrate phase read it.

## Decisions

### D1. One more positively recognised form

The statement, upcased and trimmed, matches
`CREATE EXTENSION IF NOT EXISTS <name>` with an optional trailing `;` and
nothing else. A statement holding `DROP` stays unclassifiable first, as
before. Without `IF NOT EXISTS` the statement can fail on a database that
holds the extension, so it stays unread.

## Reuse record

Candidates: `Lagrange.Platform.MigrationClassifier.sql_category/1` (extended);
`Mix.Tasks.Lagrange.Migrations.Check` and `Lagrange.Hosting.Publish.Migrate`
(unchanged, they read the classifier). No new module.

## Enforcement

A unit test over the classifier and a check-task test over a fixture shop
(`deployment/FR-072/S4` to `S6`).
