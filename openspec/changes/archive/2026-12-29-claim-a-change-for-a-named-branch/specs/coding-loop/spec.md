## ADDED Requirements

### Requirement: `coding-loop/FR-391` - a claim is taken and dropped for a named branch from any checkout

`mix lagrange.loop claim --branch NAME CHANGE` SHALL take the claim on
CHANGE for the branch NAME, and `mix lagrange.loop release --branch NAME
CHANGE` SHALL drop it, from any checkout, including one whose `HEAD`
names no branch. `claim --branch` SHALL otherwise behave as
`claim CHANGE` does (`coding-loop/FR-241`): `ok` when NAME already holds
the claim, a refusal naming the holder when another holds it, and the
same message and non-zero exit when the remote does not answer. `release
--branch NAME CHANGE` SHALL drop the claim only when its branch is NAME,
on whatever host the claim was made, and otherwise SHALL refuse naming
the holder and drop nothing; `release --force --branch NAME CHANGE` and
`release --force CHANGE` SHALL drop it whoever holds it. NAME SHALL be a
valid branch name that does not begin with `loop:`; any other SHALL be
refused before the remote is read. A claim taken with `--branch` SHALL
record no checkout, so the rule of `coding-loop/FR-241` that drops a
claim of a vanished checkout or branch SHALL NOT apply to it. The forms
without `--branch` SHALL be unchanged, including the refusal when the
checkout's `HEAD` names no branch.

#### Scenario: the loop clone claims for a lane {#coding-loop/FR-391/S1}
- **GIVEN** a checkout with a detached `HEAD`, and an approved change C with no claim
- **WHEN** `mix lagrange.loop claim --branch lane/x C` runs there, and then the watch ticks
- **THEN** `refs/claims/C` exists on the shared remote held by `lane/x`, the command exits zero and names `lane/x`, and the watch starts no loop and no plan run for C

#### Scenario: the lane releases from another host {#coding-loop/FR-391/S2}
- **GIVEN** a claim on C made with `--branch lane/x` on host `loophost`, and a checkout on host `laptop`
- **WHEN** `mix lagrange.loop release --branch lane/y C` runs there, and then `release --branch lane/x C`
- **THEN** the first refuses naming `lane/x on loophost` and leaves the claim; the second drops it

#### Scenario: a taken change is refused with its holder {#coding-loop/FR-391/S3}
- **GIVEN** a claim on C held by the watch, and one on D held by `lane/y`
- **WHEN** `mix lagrange.loop claim --branch lane/x C` and `claim --branch lane/x D` run, then `claim --branch lane/y D`
- **THEN** the first two refuse naming their holders and change nothing, and the third exits zero

#### Scenario: a name that is not a branch is refused {#coding-loop/FR-391/S4}
- **GIVEN** a detached checkout and a remote that would answer
- **WHEN** `mix lagrange.loop claim --branch "loop:/x" C` and `claim --branch "a b" C` run
- **THEN** both refuse before any remote read and no `refs/claims/C` exists

#### Scenario: the plain forms are as before {#coding-loop/FR-391/S5}
- **GIVEN** a checkout with a detached `HEAD`
- **WHEN** `mix lagrange.loop claim C` runs
- **THEN** it refuses with "detached HEAD names no branch to claim for; check out a branch first" and takes nothing

#### Scenario: a named claim is not dropped as a gone checkout {#coding-loop/FR-391/S6}
- **GIVEN** a claim on C made with `--branch lane/x` two hours ago on this host, where no branch `lane/x` exists
- **WHEN** a second lane runs `mix lagrange.loop claim C`
- **THEN** the claim is refused naming `lane/x`

#### Scenario: a silent remote {#coding-loop/FR-391/S7}
- **GIVEN** a remote that does not answer
- **WHEN** `mix lagrange.loop claim --branch lane/x C` and `release --branch lane/x C` run
- **THEN** they say `no claim taken: remote did not answer` and `no claim dropped: remote did not answer` and exit non-zero

### Requirement: `coding-loop/FR-392` - `status` lists the claims with their branch and `inbox` shows each one the loop does not hold

`mix lagrange.loop status` SHALL list every live claim, one line per
claim, with the change, the holder's branch, its host and the age of the
claim, and its JSON form SHALL carry the same as a `claims` list; with no
claim it SHALL list none and say so. `mix lagrange.loop inbox` SHALL
show, for each live claim the watch of this checkout does not hold, one
row addressed to `none`, of kind `claim`, that names the change, the
branch, the host and the age and gives the command that drops it (`mix
lagrange.loop release --branch NAME CHANGE`). A claim row SHALL NOT run
`on_wait` and SHALL NOT keep the loop idle report open. A lapsed claim
(`coding-loop/FR-241`, `coding-loop/FR-344`) SHALL appear in neither.
When the remote does not answer, both SHALL show no claims and fail
nothing.

#### Scenario: status lists a claim with its branch {#coding-loop/FR-392/S1}
- **GIVEN** a claim on C for `lane/x` made on `laptop` 10 minutes ago and the watch's claim on D
- **WHEN** `mix lagrange.loop status` runs, and then with `--json`
- **THEN** both name C with `lane/x`, `laptop` and an age of about 10 minutes, and D with the loop as its holder

#### Scenario: inbox shows a lane's claim and not the loop's {#coding-loop/FR-392/S2}
- **GIVEN** the claims of S1
- **WHEN** `mix lagrange.loop inbox` runs
- **THEN** one `none` row of kind `claim` names C, `lane/x`, `laptop` and `mix lagrange.loop release --branch lane/x C`, none names D, and `on_wait` did not run

#### Scenario: no claims, a lapsed claim, a silent remote {#coding-loop/FR-392/S3}
- **GIVEN** a remote with no claim, then one holding only a lapsed claim, then one that does not answer
- **WHEN** `status` and `inbox` run against each
- **THEN** none of them lists a claim and none fails, and `inbox` says nothing waits when nothing else does
