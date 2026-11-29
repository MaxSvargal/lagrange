## Why

The owner's rule (2026-11-29, translated, said before and repeated): the number of accounts must not affect how many tasks start, at all; one harness or 101, work starts only by the load of the servers. Earlier: fill CI (178) to 90% first, 130 is for agents, no estimators, no knobs, keep it simple.

Today three places let an account count or an account's `turns` decide how much starts, and one load rule holds every start on the wrong machine:

- Each account row's `turns` caps the turns on that account: `Lagrange.Loop.Accounts` drops an account at its count and takes its slot under that cap (`lagrange@555b553c2:packages/lagrange_loop/lib/lagrange/loop/accounts.ex:345`, `lagrange@555b553c2:packages/lagrange_loop/lib/lagrange/loop/accounts.ex:348`). On 130 dev1 is held for quota, so its 10 turns are lost and dev2's 20 were raised by hand.
- The `loop_host` role sets the loop's limit of loops at once to the sum of the rows' `turns` (`lagrange@555b553c2:packages/lagrange_host/priv/ansible/roles/loop_host/tasks/turns.yml:8`, imported at `lagrange@555b553c2:packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml:173`); the watch obeys it (`packages/lagrange_loop/lib/lagrange/loop/limits.ex:42`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:148`). A held account still counts and an added one adds starts.
- The host profile renders and reads `turns` per row (`lagrange@555b553c2:packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:533`).
- A new turn waits while 130's load is over `load_per_core` times its cores, halved while a proof runs or a heavy run is aged (`lagrange@555b553c2:packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:41`). On 130 that reads `waiting: load 105.2 over 40` while 178 is idle.

## What Changes

- **One room rule (`coding-loop/FR-1922`).** A turn starts while the check seats are under 90% busy and 130 is not overloaded (load under its cores, no swap growth). Nothing else: no `load_per_core` bound for turns, no halving, no start granted to an idle machine.
- **Accounts are only sign-ins (`coding-loop/FR-1923`).** The turn takes the signed-in, unheld account with the fewest running turns. No per-account cap; the host profile has no `turns:` key on a row, and the `loop_host` role writes none and sets no turn limit (`turns.yml` deleted). A held account is skipped and never lowers the count.
- The host edit and the cleared limit are a person's task (`person/001-drop-turns-from-the-account-rows.md`): drop `turns:` from the rows of `lagrange_loop_claude_accounts` in the dev-server-host inventory, converge, and clear the stored limit with `mix lagrange.loop limits --turns none`. With no row naming `turns`, the role's `turns.yml` sets nothing.

## Supersedes

- `coding-loop/FR-412` and `coding-loop/FR-413` (living spec `loop-resources`), removed here; `coding-loop/FR-523` keeps its steal reading and loses the profile's bound.
- `coding-loop/FR-605` (approved `admit-a-starved-heavy-run-within-a-bound`): the halving for an aged heavy run. Its publication read stays.
- `coding-loop/FR-240` (approved `spread-turns-over-one-loops-accounts`): the account at its `turns` that makes a turn wait (`coding-loop/FR-240/S4`).
- `deployment/FR-375` (approved `keep-the-live-cluster`): the turn limit as the sum of the rows' `turns`. `turns.yml` is deleted here and its test file now holds `coding-loop/FR-1923/S1`; an `scr/` file there records it after approval.
- `hold-a-new-loop-turn-on-one-load-figure` (`coding-loop/FR-924`, approved, unbuilt): one figure for the turn hold. The room rule is that one figure.
- `admit-coders-and-agents-by-measured-load` (`coding-loop/FR-618`, approved, unbuilt): the seat ceiling hold for loop turns.
- `measure-busy-turns-against-each-accounts-capacity` (`coding-loop/FR-719`, `FR-720`, approved, unbuilt): busy turns against each account's `turns`. No account has a capacity now.
- `keep-each-seat-full-of-coding-sessions` (`coding-loop/FR-561`, approved, unbuilt): the `lanes_min` narrowing under load. Its measures and refill (`coding-loop/FR-562` to `FR-564`) stay.
- `pool-claude-accounts-and-place-runs-across-the-fleet` (`coding-loop/FR-842`, approved, unbuilt): an account's `turns` as a fleet count, and the share of an account's `turns` an exception entry may take (`coding-loop/FR-841`). With no `turns` an exception names only the account.
- Not superseded: `count-every-run-unit-against-the-turns-limit` (`coding-loop/FR-552`): it counts run units against the watch's machine limit, which no longer adds up accounts.

## Non-Goals

- The watch's machine limit of loops at once (`coding-loop/FR-012`, `coding-loop/FR-321`): with the account sum gone it is the cores and memory default. Open question in design.md.
- The gate's route floor, which still reads `load_per_core` (`coding-loop/FR-723`).
- Moving builds and checks off 130 (lanes `lgnobuild130-1129`, `lgroute178-1129`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1922` and `coding-loop/FR-1923` added, `coding-loop/FR-523` modified.
- `loop-resources`: `coding-loop/FR-412` and `coding-loop/FR-413` removed.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Room` (new), `Lagrange.Loop.LoadAdmission`, `Lagrange.Loop.Accounts`, `Lagrange.Loop.Runner`, `Lagrange.Loop.Reviewer`, `Lagrange.Loop.Config` (the tests' `room: :off`).
- Host: the dev-server-host inventory's account rows (person task).
