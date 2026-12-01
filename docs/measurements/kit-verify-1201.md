# Test kit verification after kit-1201a and kit-1201b (kit-verify-1201)

MEASURED 2026-12-01 on the owner's Mac (local), 14 CPUs, host load 6 to 158 from other work during the runs. Trees: before `ad1e926628`, after `b4757cc043` (Lagrange main on dev1). Deps read only from `lagrange-kit-1201b/deps`. Every metric ran plain and under the lane env (`LAGRANGE_GATE=precommit LAGRANGE_TEST_KIT_MOUNT=0 MIX_TEST_PARTITION=x`). Faults ran with `--seed 1` on `lagrange_model_access` unless named otherwise.

## Verdict

Do not trust. Target 2 (12 of 12 faults) is not met: 9 of 12 after (plain), about 3 of 12 before; under the lane env 0 of the 10 model_access faults are caught in either tree. Target 3 (stability) is not met: flake runs show no failure, but the same seed draws different identity values and F11 flips its failure set run to run. Target 4 (no silent row) is not met: the coverage formatter is not registered, so skips, unbuildable actions and excluded domains print nothing.

## Metric table

| metric | before `ad1e926628` | after `b4757cc043` | target | holds |
|---|---|---|---|---|
| 1 mutation kill | cut for time (the mutate CLI has no derived-only selection) | cut | n/a | not measured |
| 2 planted faults, plain | about 3 / 12 (F2, F6 domain level, F11, F12 plain) | 9 / 12 (misses F7, F8, F12 under precommit) | 12 / 12 or misses named | no |
| 2 planted faults, lane env | 0 / 10 model_access (0 tests run) | 0 / 10 model_access; F3 and the F4/F5 fixtures caught | same | no |
| 3 flake, plain (`--repeat` R `--load 0.7`, 3 packages in parallel) | stopped at load 231: model_access 0, kernel 1, billing 1 runs, 0 failed (5 asked) | stopped at load 231: model_access 4, kernel 6, billing 4 runs, 0 failed (20 asked) | 0 failures | no failure seen; sample short of 20 |
| 3 same-seed determinism | register draws equal, rotate seeded rows differ (`provider-12421` style) | not rerun; same unseeded source `given.ex:332`, F11 flips | identical | no |
| 4 coverage, no silent row | no formatter registered | no formatter registered | every row printed | no |
| 5 read_back fields compared, average | model_access 1.25, kernel 0.50, billing none | model_access 2.50, kernel 1.08 (401 writes, 128 compare 0, 99 invalid), billing none | non-empty | partly |
| 5 matrix allow base reaching success | 100 % | 100 %; unpinned cells never compared | | partly |
| 6 cost, `--only derived` | model_access 40 tests 4.0-4.7 s; kernel 38 / 6.1-6.9 s; billing 77 / 9.0-9.7 s; storage 0 | model_access 37 / 5.0-5.9 s; kernel 36 / 10.6-10.9 s; billing 75 / 8.7-9.5 s; storage 0 | no package over +20 % without reason | kernel +70 %, reason: read_back 100 draws |

## Planted faults

| fault | before | after | lane env (both) | owner of a miss |
|---|---|---|---|---|
| F1 row hidden from everyone (`authorize_if is_nil(id)` on read) | miss (40 pass) | caught, `Credential.read` another_tenant control; caught under the precommit gate too | 0 tests | - |
| F2 cross-tenant leak (read bypass) | caught | caught | 0 tests | lane env: new change |
| F3 truncated optional decimal (`CreditPurchase.open` rounds `:rate`) | miss with read_back enabled (94 pass) | caught with read_back enabled (`:rate: input 0.5, read 1`), also under lane env; committed billing config derives no read_back, so the committed suite misses it | after caught | new change: billing hand suite derives read_back, plus the set-by-action detection fix |
| F4 belongs_to keyed on a non-id field | miss (fixture) | caught (fixture) | after caught (fixture) | no product derives `:references`: new change |
| F5 a read that crashes without its optional argument | miss (fixture) | caught (fixture) | after caught (fixture) | no product derives `:without_argument`: same new change |
| F6 allow cell with invalid input | domain suite catches; matrix test passes | caught by domain suite and the matrix test | 0 tests | - |
| F7 unbuildable action that raises | miss | miss | 0 tests | draft report-what-the-kit-could-not-check |
| F8 outcomes with no companion | miss (domain suite drops register; Laws red for the wrong reason, `Tenant.provision` and an ownership error) | miss, same | 0 tests | draft report-what-the-kit-could-not-check |
| F9 typo in a skip key | miss (40 pass) | caught, ArgumentError at load | 0 tests | - |
| F10 partial hand suite | miss (Credential unmounted) | caught (register read_back, provider required) | 0 tests | - |
| F11 unseeded flip (odd provider length) | caught, failure set varies 1 to 4 per run under one seed | caught, failure set varies 3 to 5 per run under one seed | 0 tests | kit-1201a finding 8 (seeded draws) incomplete: `given.ex:332` |
| F12 `ActorIsOperator.match?` returns true | plain caught; precommit gate miss (all untouched) | plain caught; precommit gate miss (Tier matrix selected but has no pin; Credential/MediaJob skipped as untouched) | 0 tests | kit-1201b finding 12 (gate `touched?`) incomplete, plus a new change to pin the matrix |

Fixture runs (kit tests of F4/F5): before plain 7 of 10 pass, lane 2 of 10; after 10 of 10 both. Kit child-run files (6 files): before plain 14 pass, lane 11 of 14; after 19 of 19 both, so kit-1201 fixed child-run inheritance.

## Findings, ranked

1. HIGH. The matrix drops unpinned cells silently. In `matrix.ex` `against/3`, `want = expected.(cell)` inside the `for` acts as a filter when it is nil, so a cell with no pin row is never compared. The moduledoc says a missing cell fails. Only billing, kernel and observability have `test/access.matrix`; model_access has none, so any policy change there is invisible to the matrix. Pre-existing since `96f309ace3`, present in both trees.
2. HIGH. Under the lane env the mount is off (`LAGRANGE_TEST_KIT_MOUNT=0`): model_access runs 0 tests and exits 1, kernel and billing pass as untouched skips. Every model_access fault is missed in both trees.
3. HIGH. Precommit `related/2` follows only direct policy checks and changes or validations under the resource's dir. It misses delegating checks (the operator bypass goes through `Lagrange.Resource.Checks.ActorIsOperator` to the configured check), preparations, calculations, manual and run modules, shared changes elsewhere, fragments and config; `rescue _ -> []` hides errors. F12 is missed under the gate in both trees.
4. HIGH. The coverage formatter is not registered: 31 skips, 7 unbuildable actions and the excluded domains never print. F7 and F8 are missed.
5. MEDIUM. Identity values are unseeded (`given.ex:332`, `System.unique_integer`): one seed draws different rows, and F11 changes its failure set run to run.
6. MEDIUM. `:references` and `:without_argument` are not in the mount's default derive and no package sets them; F4 and F5 are caught only in kit fixtures.
7. MEDIUM. The billing hand suite derives no read_back. Enabling it shows a false positive on `SubscriptionCharge.settle` (`:state: input :pending, read :mismatch`): the set-by-action detection misses custom change modules. This conflicts with the kitfix-1201 row that reports billing green with read_back.
8. MEDIUM. A member-refused policy regression becomes a green skip (15 model_access actions are skipped as member-refused).
9. MEDIUM. Outcomes drop the action from the domain suite with no message; model_access Laws fail on `Tenant.provision` ("created_by_id could not be counted") and an ownership error, red for the wrong reason.
10. LOW. Kernel derived time up about 70 % (read_back draws); under the precommit gate each test runs its own git diff (kernel 22 s for untouched skips).
11. LOW. read_back on a resource with no primary key checks nothing, silently; the without_argument rescue falls back to nil values.
12. LOW. Child-run env gaps, below.

## Child runs and the lane switches

`ChildEnv` clears `LAGRANGE_GATE`, `LAGRANGE_TEST_KIT_MOUNT`, `GATEHOUSE_TEST_PASSES` and `MIX_TEST_PARTITION`. The source rule `ops/lib/gates/source_rules/child_run_env.ex` checks `packages/*/test` and `ops/test` for `mix` and `elixir` only, does not see through `sh -c`, and `ops/seams.exs` grandfathers 81 files (40 gatehouse tests).

| child run | clears the lane switches |
|---|---|
| kit `child_suite.ex` (mix test) | yes, ChildEnv |
| ops `platform_laws_new_domain`, billing laws (mix test) | yes, ChildEnv |
| lagrange_app `publish_the_test_kit` (2 x mix test) | yes, ChildEnv |
| ops `recorded_suites_test` (mix test) | no: sets `GATEHOUSE_TEST_PASSES`, inherits gate, mount, partition |
| ops `tier_preflight` (elixir) | no: clears `GATEHOUSE_*` only |
| ops `runs_test` (mix gettext) | no |
| ops `boundary_packages`, `noop_compile`, `scratch_product` (mix compile) | no |
| ops `canary_landed`, `canary_removed` (sh -c mix run) | no, invisible to the rule |
| kit `start_split` (elixir -e), `product_migrations` (mix run), `mounted_derived` (mix compile) | no |
| kit lib `database.ex` (mix template build) | no |
| gatehouse `Load.run_once`, the flake tool (mix test) | no, inherits everything |

## Owner changes for the misses

- F7, F8, finding 4: draft report-what-the-kit-could-not-check.
- F12 under precommit, finding 3: kit-1201b gate `touched?` incomplete; new change to follow delegating checks and stop rescuing to an empty list.
- Finding 1: new change, pin the matrix or fail on a missing row (model_access gets `test/access.matrix`).
- F11, finding 5: kit-1201a seeded draws incomplete; seed identity values.
- Lane env, finding 2: new change, `Gatehouse.Tests.Lanes.recorded` sets the mount off; derived suites must run or the gate must say they did not.
- F3 on the committed config, finding 7: new change, billing hand suite derives read_back and the set-by-action detection follows custom changes.
- F4, F5, finding 6: new change, mount `:references` and `:without_argument` by default or per package.

## Not done

Metric 1 was cut for time. The after-tree same-seed determinism run was not repeated; the shared source is unchanged and F11 shows the flip. Flake repeats were reduced by host load (see metric 3 row).
