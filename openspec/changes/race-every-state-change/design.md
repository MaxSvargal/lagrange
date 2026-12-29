## Evidence

- 2026-12-29, the compiled resources of the five packages with a state
  machine: 48 update actions write a state, 24 hold `RequireState`, 24 do
  not. Of those 24, five run atomically (`Connection.pause`,
  `pause_failing`, `archive`; `Credential.revoke`, `expire`) and 19 set
  `require_atomic? false`, so they check the loaded copy alone: `Tenant` 3,
  `Connection` 2, `Thread` 1, `Beam.Gateway` 4, `DomainRegistration` 1,
  `TaskRun` 8.
- Four more declared transitions write the state where the kit does not see
  it. `Deployment.advance` takes its target as an argument and locks the row
  first. `Message.settle` takes its target as an argument and holds no lock.
  `Connection.update_settings` and `replace_credentials` write `draft` when
  the loaded copy is active (`Changes.BackToDraft`), so a late save can bring
  an archived connection back to draft. This was read, not run.
- The same day, a throwaway PostgreSQL 18 and the kernel's own test case:
  - a store offboarded by one caller, then suspended by a caller holding the
    earlier copy, ended `suspended`;
  - eight callers of `Tenant.suspend` with one copy: eight succeeded. Eight
    of the guarded `Tenant.offboard`: one succeeded, seven were refused;
  - the atomic `Connection.pause`, waiting on a second connection that
    archived the row: refused with `NoMatchingTransition` after the wait, and
    the row stayed `archived`.
- Only `packages/lagrange_engine/test/lagrange/engine/gate_races_test.exs`
  uses the race kit on a platform resource: four of the 48. The kit law
  `:transition_race` races unguarded transitions too, but it is tied to the
  extension `Lagrange.Resource.Verification`, which only `DomainRegistration`
  has, in a domain the test configuration drops. This was read, not run.
- Not measured: how often it happens to a person, and the other 18 actions.

## Reuse record

- `Lagrange.Resource.Test.Transitions` (`lagrange_resource`): extended. It
  has the callers, the seeds, the inputs and the verdict.
- `Lagrange.Resource.Changes.RequireState`: used as it is.
- `Lagrange.Engine.Transitions.refused?/1`: already names the two errors that
  mean "someone else got there first". The kit is in a lower package and
  states the same two.
- `AshStateMachine.Info`: gives the declared transitions.
- `Lagrange.Resource.TestKit` law `:transition_race`: not extended, see
  Options.

## Decisions

- D1: `use Lagrange.Resource.Test.Transitions, app: :lagrange_kernel` reads
  the application's modules, keeps the Ash resources with a state machine,
  and takes each update action that a transition declares or `RequireState`
  guards. `seed:` and `inputs:` are given per resource.
- D2: an action with no guard is raced from the first `from:` state of its
  transition. The first is enough: the guard's states must equal the
  transition's (`agents/FR-262`).
- D3: a refusal is `StaleRecord` or `NoMatchingTransition`. The second is
  what an atomic transition answers, and what a caller that loads late gets.
  Any other error fails the race, so a broken seed is never read as a
  refusal.
- D4: leaving an action out needs its resource, its name and a reason. The
  four of the evidence start there, because each has more than one target.
  Three of them take the row lock `Deployment.advance` has and choose the
  target from the locked row, so a settings save on a connection that was
  paused meanwhile is kept and the pause stays.
- D5: the 19 actions get `RequireState` with the states of their
  transitions. The five atomic ones are not touched; their races must pass as
  they are, and one that does not is guarded like the rest.
- D6: a refused late caller sees what a caller sees today when the loaded row
  is in the wrong state. Callers in `lib/` that match on
  `NoMatchingTransition` alone take both errors.

Enforcement: the derived races, in the packages' suites run by `precommit`
for a changed package and by `mix check` for all. No gate step is added.

## Forward review

### Related changes

- `make-the-derived-suites-pass-the-domains-the-platform-drops` returns
  whole domains to the kit laws. It does not change what the race law is tied
  to; when it lands, a resource may be raced twice, which costs time only.
- `verify-money-and-state-attributes` says which attributes hold money and
  state. It races nothing.
- It extends `testing/FR-038` and leaves its scenarios as they are.

### Options

Two-way door: no stored data changes, and removing a guard restores the old
behaviour.

- Chosen: derive from the application's modules in one test file.
- Tie the kit law to `AshStateMachine`: rejected. It would add failing tests
  to every product on upgrade and still miss the dropped domains.
- Make `StateGuard` demand a guard: rejected. It breaks a product's build and
  refuses actions that are atomic on purpose.
- Write the races by hand: rejected. The next action would again have none.

### Load and time budget

Production: one more condition on the primary key's `UPDATE`, and one locked
read in three actions that a person starts or a message settles once.
Tests: up to 48 races of eight callers. The time per package is measured in
task 3.1; above 30 seconds for one package the callers go down to four.

### Complexity

O(state changes) tests, O(modules of the application) at compile time.

### Resource bounds

Eight callers on the test's own sandbox connection. Nothing outlives a test.

### Recursion and re-entry

n/a: an action does not call itself, and a refused caller is not retried.

### Failure and degraded mode

A refused caller writes nothing and its `after_action` work does not run. The
loop's `TaskRun` has callers that ignore an answer; task 2.3 reads each one,
because a refusal that was a silent overwrite before must not stop a run.

### Security and tenancy

Tenant isolation does not change. The guard makes the end of a store final
against a late suspend or resume.

### Public interface

`Lagrange.Resource.Test.Transitions` is public. `app:` and `except:` are
added; `resource:` keeps its meaning. Nineteen actions can now answer
`StaleRecord`.

### Observability

The derived test names list what is raced, and `except:` lists what is not.
No new event.

### Second and third step

Next: a product adds the file for its own state machines. After that, a race
between two different actions for a resource that needs it. At ten times the
actions the cost is test time, which the package split already divides.
