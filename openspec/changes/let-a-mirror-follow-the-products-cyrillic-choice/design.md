## Context

The hook is a POSIX `sh` script in a bare repository: no Elixir, no
checkout. `Gatehouse.Config.section(:text, root)` evaluates `.gatehouse.exs`
as Elixir, which the mirror cannot do.

## Decisions

D1. Read `git show NEW:.gatehouse.exs` per updated ref, never the working
tree and never the mirror's old head: the product's choice that arrives with
the push is the one in force after it.

D2. A conservative text match, not an evaluator. Comments are cut, newlines
joined, and exactly one `text:` list must exist whose first `cyrillic:`
setting is `:allow` as a whole word. A doubtful file (no file, two lists,
`:allowed`, a setting in another key, only a comment) keeps the check on. The
cost of a false refusal is a reworded message or a tidier config; the cost of
a false pass is a Cyrillic commit on main. Gatehouse's default for an absent
setting is `:allow`, and the mirror still requires the literal, so a product
opts in in writing.

D3. The tip decides in both directions. Judging the pushed range commit by
commit against each commit's own tree was rejected: a push is atomic, and the
mirror cannot tell which commit a person meant to be the policy change.

## Risks

A product that writes the setting through a helper or a variable is
refused; it writes the literal. Recorded as a scenario (`S8`).

## Evidence

MEASURED 2026-12-10 by lane msgcheck-1210: resher@8615c09ec was refused by the 178 mirror ("commit 2874a96f3 holds
Cyrillic on message line 1 6") while resher@8615c09ec:.gatehouse.exs line 62 holds `text: [cyrillic: :allow]`; the
local `commit-msg` hook accepted the same messages.

## Forward review

### Related changes

- Modifies `refuse-cyrillic-in-commit-messages-on-every-landing-path` (`deployment/FR-604`), on which it depends.
  The landing-path checks of `verification/FR-1426` stay as they are; they are a separate decision.

### Options

Two-way door: removing `tip_allows` from the hook script restores the unconditional check.

### Load and time budget

One `git show` and a few `grep` calls per updated ref: under 50 ms.

### Complexity

O(size of `.gatehouse.exs`) per updated ref.

### Resource bounds

One short-lived process chain per ref; no store.

### Recursion and re-entry

None: the function reads a blob and returns.

### Failure and degraded mode

Any failure to read or match returns "not allowed", so the check stays on (fail closed).

### Security and tenancy

The choice is read from the pushed commit, so anyone who may push a ref may allow Cyrillic on it. That is the same
person who may write the commit message, and the choice is a product decision recorded in the repository; the check
protects a language convention, not data.

### Public interface

The hook's refusal text is unchanged. Compatible: a product without the literal setting sees today's behaviour.

### Observability

The refusal still names the sha, the line and the ref; a pass prints nothing.

### Second and third step

A mirror could report the setting it read in a push option; not needed now.
