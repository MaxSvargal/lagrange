# SCR-001: `accounts/FR-011` forbids the declared default that `platform/FR-035` and the kernel already apply

Status: accepted

Recommended: accept: absence means the product's declared default for that subject, and silence when it declares none; the platform never writes a record for the person.

## Trigger

Signature: contradiction
Criterion: `accounts/FR-011/S1`
Iterations affected: 0 (found while proposing this change)
Cost to date on this criterion: $0.00

## Current text

> **Absence MUST mean silence.** A person who holds no record for a subject MUST
> NOT be mailed about it. [...] the three notifying paths MUST treat a missing
> record and a record that is off as the same answer, and neither may fall back
> to a platform default, an organization default, or the preference of whoever
> created the project.

> #### Scenario: nothing asked for, nothing sent {#accounts/FR-011/S1}
> - **WHEN** an event occurs for a subject a person holds no record for
> - **THEN** that person is mailed nothing
> - **AND** this holds for every subject the platform can notify about, asserted
>   over the whole set rather than one member of it

## Why the loop cannot satisfy it

`platform/FR-035` lets a product declare each subject "with its sender and
its default", and the kernel applies it: `Declaration.default?/1`
(`packages/lagrange_kernel/lib/lagrange/product/declaration.ex:73-75`)
answers true for a declared default and for `:payment_due`, and
`declared_recipients/4` (`packages/lagrange_kernel/lib/lagrange/accounts/notification.ex:64-90`)
mails every member who holds no record for such a subject. So S1, read
over every subject, already fails for `:payment_due`. This change's
`accounts/FR-092` extends the declared default to every channel; no
implementation can meet both it and S1 as written.

## Fault layer

Spec

`accounts/FR-011` forbids a platform or organization default, which is
right, but its wording also forbids the product's declared default, which
`platform/FR-035` grants and the kernel implements.

## Proposed replacement

> **Absence means the product's declared default, and silence without one.**
> A person who holds no record for a subject SHALL be told on exactly the
> channels the product's declaration names as that subject's default
> (`platform/FR-035`), and on no other; when the declaration names none,
> absence MUST mean silence. The notifying paths MUST NOT fall back to a
> platform-wide default, an organization default, or the preference of
> whoever created the project, and MUST NOT write a record on the person's
> behalf: a declared default is read, never stored as the person's answer.

> #### Scenario: nothing asked for, nothing sent {#accounts/FR-011/S1}
> - **WHEN** an event occurs for a subject the product declares no default for, and a person holds no record for it
> - **THEN** that person is told nothing on any channel
> - **AND** this holds for every such subject, asserted over the whole set rather than one member of it

The rest of `accounts/FR-011` and S2 are unchanged.

## Behavior change?

**YES**

For email it is none: the kernel already mails on a declared default
(`declaration.ex:73-75`), so the new text describes today's code. For other
channels it permits what `accounts/FR-092` adds: a declared default on
`:in_app` or a messenger reaches a person with no record. A person can still
turn each channel off (`accounts/FR-041`), and no record is written for them.

## Blast radius

contained
Capabilities affected: accounts

## Downstream regeneration required

- [ ] contract.yaml (none: `accounts/FR-011` scenarios keep their ids and tests)
- [ ] specs/accounts/spec.md (`accounts/FR-011` as above, as a MODIFIED delta in `declare-default-channels-per-subject`)
- [ ] tasks.md (none: task 2.1 of `declare-default-channels-per-subject` already tests the read)
- [ ] tests for `accounts/FR-011/S1` (assert over the subjects without a declared default)

## Alternatives considered

- Seed a preference record per member at sign-up, as RESHER change 177 does.
  Rejected: the record would read as the person's answer, which the current
  text rightly forbids, and it misses later members and later subjects.
- Keep `accounts/FR-011` and drop declared defaults for every channel but
  email. Rejected: the kernel's email default would still contradict S1, and
  every product would seed records to get an in-app default.

## Decision

By:
Date:
Rationale:

## Decision

By: person (owner, standing permission 13)
Date: 2026-11-19
Rationale: accepted as proposed; the kernel already applies a product's declared default (`platform/FR-035`), so `accounts/FR-011` keeps forbidding platform and organization defaults and stored answers on a person's behalf, and allows only the declared default.
