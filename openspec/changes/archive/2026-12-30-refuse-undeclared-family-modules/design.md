## Context

Written on 2026-12-29 from the proposal, the spec and the code, which landed with the draft. A coder request carried 153 thousand cached tokens on average, and the 157 sessions over 200 thousand carried 75% of all of them.

## Decisions

- The families are data in a product's settings; the package names none.
- The exit is read from the module's source, so the reason stands beside the code it excuses.
- The lines report refuses nothing.

## Risks / Trade-offs

- A match by a used module or a path can take in a module the declared form cannot express. The reasoned exit is the way out.
- A session that hands over earlier starts more often and pays each opening again.

## Forward review

### Related changes

`budget-the-ratchets-with-headroom` also modifies `coding-loop/FR-053`; the one archived second must carry the other's text.

### Options

Two-way door: a family is a settings entry and the soft share is one number. No other option is on record.

### Load and time budget

The rule reads the files of each declared family on a `source_rules` run; with no family declared it reads none. The lines report runs two `git diff` calls.

### Complexity

Two modules in `gatehouse`, one check in the comment budget and one changed default.

### Resource bounds

Each family has a ceiling that only a person's commit raises. A session is asked to hand over at 0.55 of `session_tokens`.

### Recursion and re-entry

None: the rule reads source and starts nothing.

### Failure and degraded mode

A ceiling file without a number is a finding. With no base to compare, no module counts as new. A diff that cannot be read gives no lines report.

### Security and tenancy

None: no tenant data is involved.

### Public interface

`source_rules: [families: [...]]`, `@moduledoc manual_exit:` or `@manual_exit`, and the default of `soft_share:`. A product that sets its own keeps it.

### Observability

A finding names the module, the family and its hint. The gate run and the hand-back state the lines per ticked task.

### Second and third step

A product declares its families; none is declared in this repository.
