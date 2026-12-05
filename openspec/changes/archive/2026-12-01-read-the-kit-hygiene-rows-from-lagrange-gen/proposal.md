## Why

The kit half of `package_surface` (`testing/FR-055`, `Ops.KitSurface`)
checks that every hygiene rule's replacement is on the test kit's surface.
It finds the rules by taking the first `packages/*/lib/**/test_hygiene.ex`
(`ops/lib/kit_surface.ex:220`), which is
`packages/gatehouse/lib/gatehouse/source_rules/test_hygiene.ex`: the
generic scanner, which holds no rows. The check therefore reads zero rules
and passes vacuously. `LagrangeGen.TestHygiene`, the module
`./.gatehouse.exs:301` names under `source_rules: [hygiene: [rows:]]`, holds
the 14 real rows.

Pointed at the right file on `land/1118f` (591ad651e), the check reports 3
findings: `:sandbox`, `:tmp_dir` and `:link`. Read through the module's
`rules/0`, it reports a 4th, `:sync_no_reason`, whose `instead` is an
`~s()` sigil that the file parser skips. With either source,
`ops/test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs`
"the real kit passes its own check" goes red. Of the rows a correct check
reaches, the 10 whose `instead` is a kit call or a `use` pass, and the 4
above do not.

## What Changes

- **The check reads the rows module, not a file glob.** The default
  rule source is the module `.gatehouse.exs` names under
  `source_rules: [hygiene: [rows:]]`, read through its `rules/0`. The
  `hygiene:` option still takes a path for fixture tests.
- **A rule is on the surface when an entry replaces it.** A rule passes
  when its `instead` names a surface entry or when a surface entry lists
  the rule in its `replaces:`. The kit's rows already declare that edge.
- **A valued tag reads by its name.** `@tag tmp_dir: <value>` names the
  `{:tag, :tmp_dir}` entry.
- **A rule can declare that it is not kit-facing.** A row with
  `kit: false` names a replacement outside the kit. The check skips it.
  The practices doc's rule table marks it.
- **Per-rule decisions** (design D3): `:tmp_dir` is already on the surface
  through `{:tag, :tmp_dir}`. `:sandbox` and `:sync_no_reason` join
  `use LagrangeTestKit.DataCase`'s `replaces:`. `:link` and
  `:git_init_branch` are declared `kit: false`. No new surface entry and no new example test are needed.

## Non-Goals

- Changing any rule's matcher, `instead` or `hint` text, which the Coder
  sees and `lagrange_gen`'s tests assert.
- Adding a kit helper for symbolic links.
- Reconciling the `replaces:` names that match no rule today
  (`:shared_mode`, `:browser_test` and others). They are a separate
  finding, recorded in design.md, Open questions.
- The gatehouse scanner (`Gatehouse.SourceRules.TestHygiene`) and the
  `source_rules` step.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: `testing/FR-055`. The check reads the configured rule set,
  accepts an entry's `replaces:` edge, and lets a rule declare that it is
  not kit-facing (S6 to S8 added).

## Impact

- `lagrange_ops`: `ops/lib/kit_surface.ex` (`hygiene_file/1`,
  `hygiene_findings/3`, `on_surface?/2`) and a new test
  `ops/test/kit_surface_rows_test.exs`.
- `lagrange_gen`: the `:link` and `:git_init_branch` rows of
  `LagrangeGen.TestHygiene` gain `kit: false`, and `@type row` gains the optional key. CHANGELOG line.
- `lagrange_test_kit`: the `use LagrangeTestKit.DataCase` row's
  `replaces:` gains `:sandbox` and `:sync_no_reason`. Its README table is
  regenerated.
- `docs/agents/testing-practices.md`: the rule table marks `link` as not
  kit-facing.
- The red-then-green oracle is the existing real-kit test of
  `kit_surface_test.exs`, which is unchanged.
