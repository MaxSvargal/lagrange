## ADDED Requirements

### Requirement: `coding-loop/FR-940` - a claim held by a branch passes to a branch that contains all of its work

A take of the claim on CHANGE (`coding-loop/FR-241`, `coding-loop/FR-391`,
`coding-loop/FR-515`) for a branch NAME SHALL, when `refs/claims/CHANGE` is
held by a branch HOLDER that is not NAME, not a `loop:` or `freeze/` claimant
and not lapsed, read the tip of `refs/heads/HOLDER` on the mirror. When that tip
is an ancestor of the `HEAD` NAME's checkout holds, and, if the claim records a
`head`, that commit is too, the take SHALL replace the claim under the lease
of the blob it read, naming NAME and recording HOLDER as `from`, SHALL print
`claim inherited from HOLDER`, and SHALL give `:ok`. A claim NAME holds already
SHALL stay as `coding-loop/FR-515` says.

#### Scenario: a lane cut from the holder's tip inherits {#coding-loop/FR-940/S1}
- **GIVEN** a claim on C by `lane/a` whose branch tip T is on the mirror, and a lane `lane/b` whose `HEAD` is T plus one commit
- **WHEN** `task_commit C 1.1` runs in `lane/b`
- **THEN** `refs/claims/C` names `lane/b` with `from` `lane/a`, the line `claim inherited from lane/a` is printed and the commit is made

#### Scenario: the chain passes on {#coding-loop/FR-940/S2}
- **GIVEN** the state after S1 and a lane `lane/c` whose `HEAD` holds the tip of `lane/b`
- **WHEN** `claim C` runs in `lane/c`
- **THEN** the claim names `lane/c` with `from` `lane/b`

### Requirement: `coding-loop/FR-941` - a claim is not inherited by a fork, a race loser, or from a loop, a freeze or a missing branch

A take that finds a claim held by a branch whose tip the claimant's `HEAD`
lacks SHALL refuse, naming the holder and the count of commits missing, and
SHALL change nothing. It SHALL refuse the same way for a holder `loop:` or
`freeze/`, and for a holder branch `refs/heads/HOLDER` the mirror does not
hold. When two descendants take at once, the replace of the second SHALL fail
its lease and the second SHALL read the new holder and decide again by
`coding-loop/FR-940`. A mirror that does not answer SHALL refuse with
`no claim taken: remote did not answer`.

#### Scenario: a fork is refused {#coding-loop/FR-941/S1}
- **GIVEN** a claim on C by `lane/a` whose tip has two commits that `lane/f`'s `HEAD` lacks
- **WHEN** `task_commit C 1.1` runs in `lane/f`
- **THEN** it refuses naming `lane/a` and `2 commits missing`, the claim is unchanged and no commit is made

#### Scenario: a loop, a freeze and a missing branch {#coding-loop/FR-941/S2}
- **GIVEN** three claims held by `loop:/x`, `freeze/y` and `lane/gone` (no such branch on the mirror), and a lane whose `HEAD` holds every branch the mirror knows
- **WHEN** the lane takes each claim
- **THEN** each take refuses naming its holder and no claim changes

#### Scenario: two descendants race {#coding-loop/FR-941/S3}
- **GIVEN** a claim by `lane/a` and two lanes `lane/b` and `lane/c`, each cut from the tip of `lane/a` and unrelated to each other, taking at the same moment (the second replace is held back until the first lands)
- **WHEN** both takes finish
- **THEN** the claim names `lane/b` or `lane/c` exactly once, the other take refuses naming the winner and `1 commits missing`, and no claim names both

#### Scenario: the mirror does not answer {#coding-loop/FR-941/S4}
- **GIVEN** a claim held by `lane/a` and a remote that refuses connections
- **WHEN** a descendant's take runs
- **THEN** it refuses with `no claim taken: remote did not answer` and makes no commit
