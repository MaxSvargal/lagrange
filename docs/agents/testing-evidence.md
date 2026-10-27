# What makes a test evidence

Read this when writing or keeping a test that grades a requirement, when
ticking a task in `tasks.md` (the fault-injection record), when writing a
browser test, or when a gate fails and the test looks like the obstacle.

Principle IX: a test is evidence only when its expected result comes from
somewhere other than the implementation it judges.

## Pinned, guarded or deleted

**A test file names what it defends.** Each `*_test.exs` is in one of three
states. *Pinned*: its `describe` or test names carry the id of the live
requirement or scenario it grades (`accounts/FR-004/S1`), or it carries a
`scenario:` tag. *Guarded*: no requirement id is the right home, so the line
after its `use` says what it defends: `# guards: <sha>, <the defect>` for a
regression guard, `# guards: <the tool's contract>` for tooling, `# guards:
<cap> requirement: <title>` for a requirement with no id, and `# guards:
unstated -- <rule>` for behavior no requirement states yet. *Deleted*: a
pinned sibling catches the same fault, proven by one injection that turns
both red; a security, tenancy or data test is never deleted this way. `mix
lint.comments` fails a test file in none of the three, on the files a commit
touches and over the whole tree before a push to `main`. (check:
lint.comments)

## Linking a scenario to its test

**A scenario is linked when a test key is its id or begins `<id>/`.** The key
is `@tag subject:` or `scenario:`, or a `describe` or test name. A key naming
only a requirement links none of its scenarios, and an interpolated key links
by its literal prefix. One test covering several scenarios takes a list,
`@tag subject: ["<id>/S1", "<id>/S2"]`; each key links its scenario. A living scenario with no test is listed in
`ops/baselines/unlinked_scenarios.baseline`; a linked one is removed from it.
(check: product_tests)

**A subject key is `Module`, `Module.function` or `Module.function/arity`,
then `/<behaviour>`.** The module must be defined in `lib`, `dev`,
`priv/repo`, `test/support` or `ops/lib`, and the function public at that
arity (`defp` does not count). A key that is neither a subject nor a scenario
id is an orphan. (check: product_tests)

`mix openspec.scenario.skeleton <id> [--action Mod.action]` prints a keyed
test, or an `Lagrange.Examples` example, that fails with "body not written".

## Properties over examples

`stream_data` is available in every app, so `use ExUnitProperties` works
wherever you write tests. Behavior you can phrase as "for all X, Y holds"
(normalization, ordering, idempotence, round-trips, quota arithmetic,
hostname and slug handling) is a `property`, not a table of examples: an
implementation can memorize a table. Where the interesting inputs are a
small hostile alphabet, a seeded loop beats a generator
(`apps/axonn/test/axonn/routing/hostname_normalization_test.exs`); say so in
the test when you choose it.

## Fault injection

**Fault injection is per change, and a tool does it.** Before a task is
done, `mix mutate` breaks the logic the task authored and runs the tests
that load it. `mix mutate --function Mod.fun/2` (or `--file`, `--module`, or
nothing for the diff against `main`) plans one mutant per site of nine
operators (comparison, arithmetic, boolean, guard, default return, pipe
stage, tag swap, literal, branch), runs a baseline of the test files whose
closure holds the file, then each mutant compiled over the original through
`GATEHOUSE_MUTANT` in its own process group under a timeout. The source tree is
never written. `--dry-run` prints the plan; `--report` writes counts to
`_build/mutation/report.json`. A survivor means the suite asserts your
implementation rather than the requirement: the fix is a better oracle, not
more coverage. It runs on demand only, never in a gate. `mix mutants.check`
fails `mix verify` when a behavior-changing task is ticked with no record: it
catches a missing record, not a missing injection, which is why `mix mutate`
writes the record from a mutant it watched die. (check: mutants.check)

**The record grammar.** Two lines, indented under the task, written by `mix
mutate --function Mod.fun/2 --record <change>/<task>` from the first killed
mutant (or the one `--mutant <id>` names); recording twice replaces the
pair:

```
- [x] 3.2 Reject a hostname label longer than 63 characters
  Fault-injection: apps/axonn/lib/axonn/routing/hostname.ex -- flipped `<=` to `<` in label_ok?/1
  Caught-by: apps/axonn/test/axonn/routing/hostname_test.exs:41 -- "rejects a 64-character label"
```

`Fault-injection:` names a path and, after ` -- `, the edit made to it,
specific enough to reproduce. `Caught-by:` names the test file, optionally
`:line`, and after ` -- ` the test's name. The separator is ` -- `, not a
colon, because the one-line form lives in `openspec/config.yaml`'s
`rules.tasks` and a plain YAML scalar cannot contain `": "`.

Record the fault the test actually caught. A survivor is the finding: fix
the oracle and record against the strengthened test, turn it into an open
task with `--to-task <change>`, or accept it with `--accept <change>/<task>
--mutant <id> --reason <why>`, which writes a `Survivor-accepted:` line and
refuses an empty reason.

**Behavior-changing is the default; the marker is an opt-out.** A task that
needs no record says so, with a reason, anywhere in its own block:

```
- [x] 2.1 Define the record grammar in one place and point at it from the
  other {no-behavior: prose and one config rule; no logic to inject a fault into}
```

`mix mutants.check` reads that marker and nothing else about intent. An
opt-in marker would be forgotten in silence; a forgotten opt-out costs a red
gate. The reason is mandatory. The alternatives are in
[`measurements.md`](measurements.md).

## Browser tests

**Browser tests assert business process, not appearance.** The suite in
`apps/axonn_web/test/axonn_web/browser/` runs `phoenix_test_playwright`
against the real product and asserts the journey a user runs (sign in,
create the organization, send the brief, watch the frame arrive, edit the
element) as acts and the state the product must claim after each. It must
not assert a picture: golden screenshots and pixel diffs stay ruled out
(`studio-surface-system`). (unenforced)

A browser test asserts what the system does (state, data flow, keyboard
operability, focus order, ARIA exposure, persistence, streaming, timing) and
never how it is drawn. A rendered-appearance question belongs in `mix
design.lint` and the token source. (check:
apps/axonn_web/test/axonn_web/browser/appearance_discipline_test.exs)

**A browser test reads the document and the accessibility tree.** It finds a
control by role, label or id, and asserts text, attributes, `data-state` and
focus. A file that must read style anyway (`getComputedStyle(`,
`getAnimations(`, `.styleSheets`, `transitionDuration`) carries a `#
reads-style: <reason>` line under its `defmodule`: fidelity to a value the
design publishes, focus visibility, a control shown or hidden, or a wait
that grades nothing. The discipline test scans the browser, promoted and
support trees and names any file that reads style without that line.
(check: apps/axonn_web/test/axonn_web/browser/appearance_discipline_test.exs)

**Flake is a defect in the test.** An intermittent browser failure is a
missing predicate. Wait on the state the product will be in, never on a
sleep, a retry-to-green or a raised timeout. Where the predicate cannot be
stated, delete the assertion and say so.
`apps/axonn_web/test/axonn_web/browser/front_door_test.exs`
and `apps/axonn/test/axonn/design/variant_selectability_test.exs` carry
worked examples. (unenforced)

**Signing an agent's browser in.** To look at a signed-in page in a browser
you drive (the desktop app's built-in browser, Chrome), run `mix
lagrange.dev.sign_in` from the umbrella root beside the running server, open the
link on the last line it prints (about 30 s), then `/workspace/studio`, which binds or founds the
organization. No password is typed. The link signs in once and lives five
minutes. `--email` picks the account (default `agent@example.test`, created
and confirmed when absent); `--url http://localhost:4000` sets the origin
when the browser is not on `https://axonn.local`. The task exists in `:dev`
and `:test` only (`testing/FR-087`).

## A guard is a guard once you have watched it fail

* **Run it against a deliberately wrong implementation.** Prose cannot
  decide whether a guard guards.
* **Perturb every input, not the first.** A digest guard that mutates input
  1 of 3 passes while inputs 2 and 3 move freely.
* **Grade the artifact, not the source that produced it.** Read what a
  generator generates (`Scaffold.file_set/3`), never a regex over the
  generator's module attributes. (unenforced)
* **Put the guard in the fast tier.** A guard that only runs under
  `:machine_global` fires after the mistake has shipped.
* Derive a fixture's identity from a digest of its inputs; then every byte
  of a digested file is load-bearing, comments included.

## Two things that are never the answer

* **A failure outside your change's scope belongs to the change that owns
  it.** Baseline against `main`, prove the failure pre-exists (a detached
  worktree at HEAD with none of your work), report it, do not fix it. See
  [`baseline-and-collisions.md`](baseline-and-collisions.md). (unenforced)
* **Weakening a test to pass:** see [`issue-tracker.md`](issue-tracker.md).
