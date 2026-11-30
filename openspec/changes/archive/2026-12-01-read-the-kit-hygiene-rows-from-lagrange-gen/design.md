## Context

See proposal.md, Why. `Ops.KitSurface.kit/1` takes `hygiene:` as a file
path and defaults it to `hygiene_file/1`, the first match of
`packages/*/lib/**/test_hygiene.ex`. It parses that file and keeps each map
literal whose `name` is an atom and whose `instead` is a binary.
`on_surface?/2` matches `instead` against three forms: `@tag <name>`,
`use <Module>` and `[Module.]fun/arity`.

`ops` already depends on `lagrange_gen` (`ops/mix.exs`, `only: [:dev,
:test]`), and `Gatehouse.Config.section(:source_rules, root)` returns the
`hygiene: [rows: LagrangeGen.TestHygiene]` setting that the `source_rules`
step reads.

MEASURED 2026-11-19 on `land/1118f` (591ad651e), from `ops/` with
`mix run --no-start`, as findings of `Ops.KitSurface.kit/1`:

| Rule source | Rules read | Findings |
| --- | --- | --- |
| default (gatehouse's scanner file) | 0 | none |
| `packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex` | 13 of 14 (`sync_no_reason` is a sigil) | `sandbox`, `tmp_dir`, `link` |
| `LagrangeGen.TestHygiene.rules/0` | 14 | the three above and `sync_no_reason` |

## Goals / Non-Goals

**Goals:** the check reads the rule set the `source_rules` step reads, and
the real kit passes it with no rule silenced by the parser.

**Non-Goals:** a new rule-set format, and any change to what the
`source_rules` step reports to a person or the Coder.

## Decisions

- **D1. The rows come from the configured module.** The default `hygiene:`
  is the `rows:` module of `source_rules: [hygiene:]` in the root's
  `.gatehouse.exs`, and the rules are its `rules/0`. `hygiene:` also
  accepts a module, and still accepts a path, parsed as today, so the
  existing fixture test keeps its form. A finding's `file` is the module's
  `inspect/1` when the rules come from a module. A root whose
  configuration names no rows module checks no rules, as `nil` does today.
  *Alternative:* name the file by its path
  (`packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex`). Rejected: a
  path still drifts from the module the gate runs, and the parser still
  misses a sigil `instead`. *Alternative:* read the module's compile
  `:source`. Rejected: `mix gatehouse.lane.new` clones `_build`, so the
  recorded source can name another checkout.
- **D2. Two edges put a rule on the surface.** A rule passes when its
  `instead` parses to an entry, or when an entry's `replaces:` holds the
  rule's name. The second edge is already declared data on every surface
  row, so the kit, not the check, says which entry stands in for a prose
  replacement. `on_surface?/2` reads `@tag name: value` by `name`.
  *Alternative:* rewrite each prose `instead` as an entry call. Rejected:
  that text is what the Coder and a person read, and
  `packages/lagrange_gen/test/lagrange_gen/test_hygiene_sandbox_test.exs`
  asserts it.
- **D3. Per-rule decisions.**

  | Rule | Replacement today | Decision |
  | --- | --- | --- |
  | `tmp_dir` | `@tag tmp_dir: Gatehouse.Tests.TmpDir.run()` | On the surface: `{:tag, :tmp_dir}` already replaces `[:tmp_dir]`, and the valued tag parses (D2). No data change. |
  | `sandbox` | the kit's `sandbox:` option, through the case template | Kit-facing: `use LagrangeTestKit.DataCase` owns checkout and mode. Its row's `replaces:` gains `:sandbox`. Example: `test/examples/data_case_test.exs`, unchanged. |
  | `sync_no_reason` | `async: false, reason: "..."` on a kit case | Kit-facing: the option belongs to `use LagrangeTestKit.DataCase` (its moduledoc). Its row's `replaces:` gains `:sync_no_reason`. Same example. |
  | `link` | a tree under `System.tmp_dir!/0` that `on_exit` removes | Not kit-facing: the hint says a `tmp_dir` tag is the wrong home for a link, and no kit helper owns one. The row gains `kit: false`, and the practices doc's rule table marks `link` "(not kit-facing)". |
  | `git_init_branch` | `git init -b main` | Not kit-facing: added on main after this draft (c2fc8e339, 2026-11-21); its remedy is a git flag, and no kit helper owns a repository. The row gains `kit: false`. The practices doc has no row for it. |

  No rule needs a new surface entry or a new example test.
- **D4. `kit: false` is the only exemption, and it lives on the row.** The
  check skips a row with `kit: false`, so it reads one key, not a list in
  `ops`. *Alternative:* an exemption list in `.gatehouse.exs`. Rejected: it puts
  a fact about a rule away from the rule.

Enforcement: the `package_surface` step (`Ops.Gates.Runs` calls
`Ops.KitSurface.main/0`) in `mix precommit`, graded by
`ops/test/kit_surface_rows_test.exs` (S6 to S8) and by the existing
real-kit test of
`ops/test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs`.

## Reuse record

- `Gatehouse.Config.section/2`: adopted for D1. It is what
  `Gatehouse.SourceRules.config/0` reads, so both steps see one setting.
- `LagrangeGen.TestHygiene.rules/0`: adopted as the rule source. It is the
  public reader the `source_rules` step and `mix lagrange_gen.check_tests`
  use.
- `Gatehouse.SourceRules.TestHygiene`: considered as the reader and not
  adopted. It scans trees and builds findings, and has no list-the-rows
  function to share.
- `Gatehouse.PackageSurface.parse/1`: kept only for the path form of
  `hygiene:` (fixture tests).
- The `replaces:` field of `LagrangeTestKit`'s `@surface` rows and of each
  package's `Lagrange.TestKit.Test`: adopted as the second edge of D2. It
  is already read by `kit_table/1`.

## Risks / Trade-offs

- [The module form makes `ops` call `lagrange_gen` code at check time] →
  `ops` already depends on it in `:dev` and `:test`, the only envs the
  gate runs in.
- [Another kit row's `replaces:` names a rule only by an old name, so the
  edge of D2 is weaker than it looks] → the check still requires the edge
  to name a rule that exists by name. The stale names are listed under
  Open questions, not fixed here.

## Migration Plan

None beyond landing. Rollback is reverting the change. The step
went from vacuous to real, so a revert only drops coverage.

## Open questions

- `replaces:` holds names that match no rule today: `shared_mode`,
  `hand_tree`, `on_exit_teardown`, `browser_test`, `action_chains`,
  `basic_auth_header`, `hand_attached_query_handler`,
  `hand_written_isolation_tests`, `platform_mechanics`, `retry`, `skip`
  and `ad_hoc_excludes`. Options: (a) a later change checks that every
  `replaces:` name is a rule, and renames or drops each; (b) leave them as
  documentation. Recommendation: (a), as its own change, since it touches
  rows other lanes own. It does not change this change's specs or tasks.
