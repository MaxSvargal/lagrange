## Context

RESHER's private lints, read 2026-11-14:

| Private module | Job | Verdict |
|---|---|---|
| `ResherGates.Dashes` | U+2014 and U+2013 refused in `.md`, `.txt`, templates, `.po`, and in Cyrillic string literals of code; `--fix` rewrites to `-` | D1, D2: config of the `text` step |
| `ResherGates.Comments` | first-five-lines `# protects:`/`# guards:` in tests; comment share of `lib/` under a ceiling | D3: two shipped `source_rules` |
| `ResherGates.UiLiterals` | color literals and palette classes in assets and web files | D4: one `forbids/5` row |
| `ResherGates.RetiredClasses` | component classes in `class=` outside the kit | D4: a product rule module |

Not already covered: `Gatehouse.Ceiling` is a ratchet-file reader,
`TestIntegrity` counts assertion lines against the base, `TestHygiene`
counts banned test idioms. None reads a header or a comment share.
`end-every-gate-warning` freezes new steps (`verification/FR-1175`), so
every addition rides on `text` and `source_rules`.

## Decisions

### D1. `text: [forbid:]` beside `cyrillic:`

Cyrillic stays a named switch with its reasoned allowlist and shared
byte pattern for the commit-msg hook (`verification/FR-1053`). The new
rows are a list because RESHER's rule is one row and others differ only
in `chars:`. A product that needs an allowlist uses `skip:` globs; the
reasoned `allow:` entries and their staleness check stay Cyrillic's, so
no second ratchet appears.

### D2. Scopes by kind; strings from the tokenizer

`text:` is every line, for prose and templates. `strings:` needs code
structure: the step reads an Elixir file with `Code.string_to_quoted/2`
(`token_metadata`) and takes literal and sigil nodes except the value of
a `@doc`-family attribute, so a comment or a doc heredoc never matches
by construction. A file that does not parse is read as `text:` and the
finding says so, rather than passing silently. `strings_with:` filters a
literal by a regex, which is how RESHER limits the dash rule to Cyrillic
(user-facing) literals. The file is read once, by the existing listing
(`text` costs 63 s under `--all`, MEASURED 2026-11-09; the plan keeps
that figure as its ceiling).

The repair works on the same scope map, so it cannot write outside it:
it replaces by byte range of the scoped node, never by `String.replace`
of the file.

### D3. Header and ratio are two small shipped rules

Both are `Gatehouse.SourceRules` modules in `preset_modules/1`, silent
without config, so no product's gates move. `TestHeaders` reads the
first lines only. `CommentRatio` counts lines whose first non-blank
character is `#`; it is a fixed `max:`, not a ratchet. A product wanting a
ratchet uses `Gatehouse.Ceiling` on top. Heredoc lines starting `#` count
as comments; the rule is a text measure, as RESHER's is.

### D4. The two source bans need no new builder

- `UiLiterals`: `forbids("ui_literal", ["assets/css/**/*.css", "assets/js/**/*.{js,ts}", "lib/*_web/**/*.{ex,heex}"], re(regex), message, skip: ["assets/css/theme.css"])`.
  `forbids/5` takes `skip:` and a `re/1` matcher; its findings carry file
  and line.
- `RetiredClasses`: parses `class=` values with the Elixir parser and
  excludes names defined in the product's own CSS. Neither `re/1` nor
  `ast/1` can read another file, so it is `rule(name, fun)` in a product
  module that lists in `source_rules: [modules: [...]]`. `rule/2` is the
  documented escape hatch; a builder for "token in attribute minus
  names defined elsewhere" would serve one product. Missing builder:
  none.

### D5. What RESHER writes

```elixir
text: [
  cyrillic: :allow,
  forbid: [
    [name: "dashes", chars: ["\u{2014}", "\u{2013}"], replace: "-",
     scopes: [text: ["**/*.{md,txt,heex,eex,po,pot}"],
              strings: ["lib/**/*.{ex,exs}", "assets/js/**/*.{js,ts,tsx}"]],
     strings_with: ~r/[\x{0400}-\x{04FF}]/u,
     skip: ["deps/**", "_build/**", "node_modules/**", "assets/vendor/**",
            "priv/static/**", ".claude/skills/**", ".claude/commands/**",
            "test/**", "**/contract/**"]]
  ]
],
source_rules: [
  test_headers: [tests: ["test/**/*_test.{exs,sh}"], within: 5],
  comment_ratio: [paths: ["lib/**/*.ex"], max: 0.2]
]
```

The Cyrillic regex is RESHER's own text, not Lagrange's. Two RESHER
differences remain and are not claimed here: `.js`/`.ts` string scopes
need the tokenizer to parse those languages (D2 reads Elixir only), so
RESHER's JavaScript strings stay a `text:` scope or a private check until
a lane adds a reader; and RESHER's ceiling number is its own. Neither
blocks the Elixir, Markdown and template cases.

## Enforcement

- `verification/FR-1223`: `packages/gatehouse/test/gatehouse/text_forbid_test.exs`.
- `verification/FR-1224`: `.../source_rules/test_headers_test.exs`.
- `verification/FR-1225`: `.../source_rules/comment_ratio_test.exs`.

## Risks / Trade-offs

- A literal scope that parses code is slower than a line scan. The plan
  measures it on this tree with a dash rule and records the figure in
  `docs/agents/measurements.md`.
- A string split by `<>` across lines is two literals; a character
  inside either is found, and the repair edits each.
- `.js` strings are not covered (D5).

## Migration Plan

1. Land the three requirements; Lagrange's config is untouched.
2. RESHER adds the config of D5, runs `mix gatehouse.fix`, deletes its
   three modules and `resher.lint.dashes`, and moves `RetiredClasses` to a
   rule module. This is RESHER's change, not this one.

Rollback: remove `forbid:`, `test_headers:` and `comment_ratio:` from the
product config; the code is inert without them.

## Open Questions

- Should the `.js`/`.ts` string reader land here? Option A: no, RESHER keeps
  one small private check for JavaScript (recommended; the wide majority
  of its human-read text is Markdown, templates, `.po` and Elixir).
  Option B: add a tokenizer for JavaScript to this change, a larger one.
