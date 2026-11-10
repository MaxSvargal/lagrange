## ADDED Requirements

### Requirement: `coding-loop/FR-260` - one proof of a base commit per machine

When the preflight of `coding-loop/FR-021` would run the finish gate on a base commit that `coding-loop/FR-239` does not find proven, it SHALL first look for another prover of that commit on the machine: a file named by the commit under the host profile's `root`, held by a live owner, or the green proof's record `lagrange-green-proving` in the base remote's mirror naming the commit and a live process. While one exists the preflight SHALL wait and SHALL NOT run the finish gate. When the prover ends, the preflight SHALL return no reasons when the base is proven, the prover's red reason when it recorded one, and SHALL become the prover itself only when neither holds. A prover SHALL hold its file for the length of its proof, record a pass in the checkout's finish gate ledger, record a red reason beside its file, and free the file when it ends; a file whose owner is gone SHALL hold nothing. `lagrange-green` SHALL write the commit and its process id to `lagrange-green-proving` while a proof runs and remove it once the verdict is recorded. The watch SHALL start no code loop while its base commit has a prover, and SHALL record each change it holds with a reason naming the prover.

#### Scenario: a base another loop is proving {#coding-loop/FR-260/S1}
- **GIVEN** a base commit whose file under the profile's root names a live owner, which then records a pass in the checkout's ledger and frees the file
- **WHEN** a second loop's preflight runs on that base
- **THEN** it prints that the base is being proved, does not call the finish gate, and returns no reasons once the file is freed

#### Scenario: a base the green proof is proving {#coding-loop/FR-260/S2}
- **GIVEN** a checkout whose base remote is a local mirror holding `lagrange-green-proving` that names the base commit and a live process
- **WHEN** the preflight runs, and the mirror's `green` then moves to the base and the record is removed
- **THEN** the finish gate is not called and the preflight returns no reasons; had `lagrange-green-failed` named the base instead, it returns one reason naming the base as red and the marker's text

#### Scenario: a prover that died holds nothing {#coding-loop/FR-260/S3}
- **GIVEN** a base commit whose file under the profile's root names an owner that is gone
- **WHEN** the preflight runs
- **THEN** it calls the finish gate on the base, and the file is gone after it

#### Scenario: a verdict is shared {#coding-loop/FR-260/S4}
- **GIVEN** an unproven base
- **WHEN** the preflight proves it green, and another preflight waits on a prover that records a red reason
- **THEN** the checkout's finish gate ledger records the pass, so `Gatehouse.Gates.passed?/3` holds at the base, and the waiting preflight returns the prover's reason without calling the finish gate

#### Scenario: the watch holds starts while the base is proved {#coding-loop/FR-260/S5}
- **GIVEN** an approved, planned change and a base commit with a live prover
- **WHEN** the watch reads the base
- **THEN** it starts no loop and records the change as waiting with a reason naming the prover; once the prover is gone it starts the loop

#### Scenario: the green proof names what it proves {#coding-loop/FR-260/S6}
- **GIVEN** a mirror whose main tip has no verdict
- **WHEN** `lagrange-green` proves it
- **THEN** while the proof runs `lagrange-green-proving` holds the tip and the script's process id, and after the verdict the file is gone

### Requirement: `coding-loop/FR-261` - a loop on main starts from green

When a loop starts with no base given, or with the base `main` or `origin/main`, and the checkout has `refs/remotes/origin/green` whose `openspec/changes/<change>` is the same as on that base for every change the loop runs, the runner SHALL cut the loop's branches from `origin/green` and SHALL run the preflight of `coding-loop/FR-021` on `origin/green`, so `coding-loop/FR-239` finds it proven and no loop proves main itself. The loop SHALL land on, merge from and diff against the base as before. A base given other than `main` or `origin/main`, a checkout without `origin/green`, or a change that differs on `origin/green` SHALL leave the base as given.

#### Scenario: a loop on main starts from green {#coding-loop/FR-261/S1}
- **GIVEN** a checkout whose `main` is one commit ahead of `refs/remotes/origin/green` and whose change is the same on both
- **WHEN** a loop starts on the change with no base given, and another with the base `main`
- **THEN** each prints that `origin/green` is already proven by green and calls no finish gate in its preflight; given the base as the commit of `main`, or with the change edited on `main` only, the preflight calls the finish gate
