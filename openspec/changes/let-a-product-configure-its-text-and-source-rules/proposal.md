## Why

RESHER keeps three small private lints that do what the platform's gates
almost do. Each one is a module to maintain, test and keep in step with
the gate runner. A platform product should state them in
`.gatehouse.exs`. MEASURED 2026-11-14 by reading the RESHER tree
(`tools/gates/dashes.ex` 94 lines, `comments.ex` 41, `retired_classes.ex`
174, `ui_literals.ex` 26) and `Gatehouse.Text`, `Gatehouse.SourceRules`
and `Gatehouse.SourceRules.TestIntegrity` on `main`:

- `Gatehouse.Text` has one rule, `cyrillic: :forbid`, with a reasoned
  `allow`. RESHER forbids the long and middle dashes (U+2014, U+2013) in
  text a person reads: documentation, templates, translations, and
  string literals of code, not code comments, `@doc` heredocs, tests or
  third-party files. It also repairs them (`resher.lint.dashes --fix`).
  A character class, a scope and a repair are not expressible today.
- Test files that name what they protect (`# protects:` or `# guards:`
  in the first five lines) and a ceiling on the share of comment lines in
  `lib/`: nothing in `Gatehouse.SourceRules`, `TestIntegrity`
  (assertion counts only), `TestHygiene` or `Gatehouse.Ceiling`
  (ratchet files) does this. This is a real gap.
- `retired_classes.ex` and `ui_literals.ex` are source bans. No new
  builder is missing for them (design D4): `ui_literals` is one
  `forbids/5` row, and `retired_classes` is a product rule module built
  on `rule/2`.

The approved changes leave this open. `keep-repository-text-in-english`
made the step and its Cyrillic-only matcher (`verification/FR-1040`,
`FR-1053`). `end-every-gate-warning` freezes new gate steps
(`verification/FR-1175`); `remove-confusing-names` renames packages and
touches no rule.

## What Changes

- **Forbidden characters in `Gatehouse.Text`** (`verification/FR-1223`).
  `text: [forbid: [rule]]`, each rule naming characters, the scopes where
  they are refused, `skip:` globs and an optional `replace:`. Cyrillic
  stays as it is. It runs inside the existing `text` step, which reads
  each file once.
- **A repair** (`verification/FR-1223`). `mix gatehouse.fix` rewrites a
  rule that has `replace:`, only inside its scopes, leaving comments, doc
  heredocs and skipped files untouched.
- **Test-file headers** (`verification/FR-1224`). A `source_rules` rule,
  off unless `test_headers:` is configured, finding a test file without
  `# protects:` or `# guards:` in its first lines.
- **A comment-ratio ceiling** (`verification/FR-1225`). A `source_rules`
  rule, off unless `comment_ratio:` is configured, finding a source file
  over a share of comment lines.

No gate step is added (`verification/FR-1175`): all three live in the
`text` and `source_rules` steps.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: the `text` step, and the shipped `source_rules` rules.

## Impact

- `packages/gatehouse`: `Gatehouse.Text`, a new
  `Gatehouse.SourceRules.TestHeaders` and `Gatehouse.SourceRules.CommentRatio`
  listed by `Gatehouse.SourceRules.preset_modules/1`, `Gatehouse.Gates.fix/2`.
- `.gatehouse.exs` of a product: the config below. Lagrange itself sets
  none, so its gates do not change.
- RESHER, after landing: deletes `ResherGates.Dashes`, `Comments`,
  `UiLiterals` and `resher.lint.dashes`, and moves `RetiredClasses` to a
  rule module. A product's step is its own call; this change names the
  config it needs (design D5).

## Non-Goals

- A new gate step, or a change to `cyrillic:`, the allowlist or the
  commit-msg hook.
- Reproducing RESHER's color and class rules as shipped rules: they are
  product policy.
- Counting a comment ratio for the `ceiling` ratchet files; the rule
  holds one fixed limit.

## Metric

- Private lint modules RESHER keeps for these three jobs: 4 modules
  (335 lines) today; target 1 (`RetiredClasses`).
