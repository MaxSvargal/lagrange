## Context

See proposal.md - Why. The template's lines and their replacements:

| Line | Was | Becomes |
| --- | --- | --- |
| 44 | `mix openspec.ash.sync --check` in `mix precommit`; `pawl hook derived-zone` | a derived-section check among the product's `mix precommit` steps; the agent harness |
| 427 | `mix openspec.ash.sync --check`, in `mix precommit` | the product's derived-section check, in `mix precommit` |
| 458 | the runner's rejection -- `pawl` | the agent harness's rejection |
| 469 | `mix mutants.check` in `mix verify`; `mix mutate` | `mix openspec.check` with the product's `tick_requires:`; `mix gatehouse.mutate` |

## Decisions

### D1. Name what the product configures, not a product's tool

Where a product may or may not have a mechanism (a derived-section
check, a harness hook), the template says what the mechanism does and
that the product lists it, so the sentence stays true in a product that
has none yet: the clause is then review-enforced. Where Lagrange ships
the tool (`mix openspec.check` reads `tick_requires:`;
`mix gatehouse.mutate`), the template names it. Alternative: delete the
mechanism lines. Rejected: they tell the reader how the rule is held.

### D2. A closed list in the test

The test lists the tasks the template may name instead of resolving
them against the workspace, so adding a task to the template is a
deliberate edit of the test. `mix gatehouse.prompt_names` resolves
names generally; this test pins the one template every product copies.

### D3. A patch, not an edit

The protected-paths hook refuses an agent's write to any file named
principles.md. The patch carries the template edit, the test that would
fail without it, and the test's `old_names` row together, so applying
it leaves the gates green.

## Risks / Trade-offs

- [A product's agent followed the old command names] → Those commands
  stay the product's; the template now points at the product's own gate
  list, which names them where the product ships them.

## Amendment 2026-11-18 (rules and gates review)

Grounding, checked on this tree: the template's opening lines 3 to 7 say a
repository "states its own principles ... under the numerals these leave
free (I, II and IV to VII), and both files bind", and its headings are
III and VIII to XIII. A product's `openspec/principles.md` (RESHER's, read
on 2026-11-18) restates III and VIII to XII in its own language,
defines XIII as a language and typography rule while the template's XIII
is "Extract, Don't Invent", and adds XIV to XVI. Both XIIIs bind and no
check reads either heading (rules review F10). `Gatehouse.OpenSpec.checks/0`
lists no principle check.

### D4. The headings are the ownership; one line states it

The template's `### <numeral>.` headings already say which numerals it
owns. The new `Owned numerals:` line repeats them in a form a reader and a
check both see first, and `platform/FR-275/S1` keeps the two equal, so the
line cannot drift from the headings. The check reads the line, not the
headings, so a heading added without the line fails the template test
before any product sees it. Alternative: a list in `Gatehouse.OpenSpec`
code. Rejected: the owned set would then live apart from the text it
describes.

Enforcement: `platform/FR-275` in
`test/gatehouse/open_spec/principles_template_test.exs`, run by the
package's `mix test` in `mix precommit`.

### D5. Compare titles; a restatement is an override too

The check compares the heading title after the numeral, trimmed. A
product that restates an owned principle in its own language has another
title, so it declares an override entry with a reason (for example
"restated in the product's language") the same way a replacement does.
Comparing bodies was rejected: bodies are long and are edited for wording,
so the check would fire on every amendment. An own prefix is any heading
token that is not a Roman numeral (`R1.`, `P-2.`); the check ignores it.
The entries sit in `openspec: [principle_overrides:]`, read through
`Gatehouse.OpenSpec.settings/1` like `freeze:`; when
`declare-gatehouse-settings-in-one-schema` lands, the key moves into its
schema with the rest of `openspec:`. The rule itself ("a principle
numeral binds once") is a registry entry of
`declare-every-rule-in-one-registry` whose enforcement point is this
check; this change does not write that entry.

Enforcement: `Gatehouse.OpenSpec.PrincipleNumerals`, a `Gatehouse.Check`
listed in `Gatehouse.OpenSpec.checks/0`, blocking, so
`mix gatehouse.openspec.check` and the `openspec` gate step fail on it.

### D6. A template edit is a person task

The protected-paths hook refuses an agent's write to any file named
principles.md, and `Gatehouse.OpenSpec.Escalation` marks a change whose
tasks or patches name one. So task 3.1, which edits the template, is a
`{person: person/003-declare-the-template-numerals.md}` task, as task 1.1
applied a person patch (D3). The person file states the exact new text.
The agent tasks (3.2, 3.3) touch only the test, the check and docs, and
run after 3.1.

Enforcement: the existing protected-paths hook and the escalation check;
no new mechanism.

### Reuse record (amendment)

Checked: `Gatehouse.OpenSpec.Freeze` (the shape of a settings-driven
check with a reasoned escape, reused as the pattern),
`Gatehouse.OpenSpec.Tree` (it loads changes, not the principles file, so
the check reads the two files directly), `Gatehouse.OpenSpec.Escalation`
(already names principle edits; unchanged), `mix gatehouse.prompt_names`
(names, not numerals; unchanged). Nothing in `gatehouse` or
`gatehouse_openspec` parses principle headings today.

### Forward review (amendment)

- Deletes: the prose list of fixed free numerals in the template's
  opening section.
- A product with restated numerals turns red at its first
  `mix gatehouse.openspec.check` after it takes the new
  `gatehouse_openspec`; the finding names each numeral and the fix (an
  override entry or a renumber), so the product decides before it
  upgrades.
