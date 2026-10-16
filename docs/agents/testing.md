# Writing tests here

The rules that decide whether a test is *right* live next to the machinery that
enforces them — `apps/axonn/test/support/data_case.ex` for the sandbox tag, the
two `test_helper.exs` for the tiers, `mix.exs`'s aliases for the gates. This
page is the short form and the index. Where it and one of those disagree, they
win: they are executed, this is prose.

Everything below was written down because it was paid for once.

## Pick the run, not the suite

| While you are | Run | Costs |
| --- | --- | --- |
| iterating on one module | `mix test path/to/thing_test.exs` | 4.37s in `apps/axonn` on a reused server, MEASURED 2026-09-26 |
| iterating inside one app | `mix test --exclude machine_global:true` from that app | 109.0s / 2192 tests in `apps/axonn`, MEASURED 2026-09-03 |
| about to commit | `mix precommit` | 2.07s on a clean tree, 10.07s before its diff-scoped steps skipped, MEASURED 2026-09-26 |
| checking what a diff can break | `mix test.affected --since main` | the test files whose closure holds a changed file, in `prepush`'s lanes; `--dry-run --explain` prints them and why |
| about to push to `main` | `mix prepush` | the steps and lanes are in `mix.exs` ([`gates.md`](gates.md) says why); its suite step is `mix test.affected`, the files with no recorded pass, then `mix test.contracts` (every open change's graders) and `mix test.tiers` (the tiers below that no default run includes). The whole tree took 1678s, MEASURED 2026-09-26 at load average 8.6 |
| after changing `ops/ports.exs` or `Ops.TestClosure` | `mix test.lanes --full` | every suite; records passes and fails on a closure miss |
| touching the sandbox or generation | `mix test --only machine_global:true` | ~250s, needs Docker |

Do not run all tests while you iterate: the suite is too long. Run only your
own, and let the git hooks run the rest at the end of the work. Before a
commit, `mix test.affected --since main` runs what your diff can reach. (unenforced)

**A test file runs when what it loads changed** (`testing/FR-001` to
`FR-004`). `Ops.TestClosure` gives each test file a closure: the test, every
file defining a module it names, transitively, and `mix.lock`, `config/`, the
migrations and the test helpers. A port in `ops/ports.exs` is crossed only to
the implementation `config/test.exs` names. A pass is recorded under the hash
of the closure's contents in `$(git rev-parse --git-common-dir)/axonn-test-passes`,
shared by every worktree; a file whose key has a pass does not rerun. A
failure, a whole-file skip and any file tagged `machine_global` are never
recorded; `machine_global` files run when their closure changed since the
upstream base. A module named only at run time (a string, a computed
`apply/3`) is outside the closure: `mix test.lanes --full` reports a file
that fails under a key that had passed, and the fix is to name the module
where the parse sees it. A grader that scans a source tree rather than
naming modules (`context_exports_test.exs`) declares `@moduletag closure:
:tree`, and every source file is in its closure. `mix test.affected --prune`
drops keys older than 30 days. (unenforced)

`.githooks/pre-push` runs `prepush` **only for a push whose destination is
`refs/heads/main`** (or `master`); every other destination gets
`mix openspec.check`, so a feature branch is not taxed with the umbrella suite.
`mix setup` installs the hook. Nothing runs the suite at commit time or on a
merge.

**Scoped runs reuse a server; full runs get a fresh one.** A run with at
least one path and no `--only machine_global:true` is *scoped*: it reuses one
PostgreSQL container per worktree, labelled with the worktree and a digest of
the migrations, and provisions it only when a migration is missing. Anything
else -- no paths, `--only machine_global:true`, or `mix prepush`, which sets
`AXONN_TEST_FRESH_DB=1` -- is *full* and gets a container of its own, removed
when the run ends. `run_mode/2` in
`apps/axonn/test/mix_tasks/axonn.test.container.ex` is the rule. Changing a
migration starts a new reused server and removes the old one. The reused
server runs only during a scoped run: the run starts it, stops it when it
ends, and keeps its data for the next one.
`mix axonn.test.db --status` shows the worktree's server and
`mix axonn.test.db --stop` removes it; every run also removes servers whose
worktree directory is gone or that have been stopped for over three days, and
stops any left running with no run holding its lock.

**Concurrent runs do not collide.** A scoped run holds
`_build/test/axonn_test_db.lock` while it uses the reused server. A second
scoped run in the same worktree does not wait: it prints that the lock is held
and takes a fresh container, as a full run does. A lock left by a dead run is
retaken. So two runs never share a database, and two worktrees testing at once
are independent. ⚠️ Setting
`AXONN_DB_HOST` — to any value — opts out of that and points the run at one
named server, where two runs share a database and `Axonn.DataCase`'s
`:real_schemas` sweep truncates the other's tables. That is what made "agents
share one Postgres" true through 2026-09-04, when five `apps/axonn_web` Studio
failures turned out to be contention and vanished on a solo re-run. It is unset
in `.env` as of 2026-09-09; set it only to point a run at a server on purpose,
and own the scheduling when you do. Prefer a scoped run while iterating because
it takes seconds, not because a full one is unsafe. (unenforced)

⚠️ **The database is not the only shared resource.** `apps/axonn_web`'s
endpoint port is hashed from the checkout directory and `MIX_TEST_PARTITION`
(`config/test.exs`) -- 4879 was one checkout's hash, not a constant. Two web
suites of the SAME checkout and partition share it: MEASURED 2026-09-09, the
second dies before its first test with `:eaddrinuse` → `** (Mix) Could not
start application axonn_web`, and one that merely *races* the first fails in
modules that have nothing to do with the change -- eight `OrganizationSettings*`
failures that day, 25/25 alone. Web suites in different checkouts, or in
different partitions of one, get different ports and do not collide. (unenforced)

`apps/axonn` and `apps/axonn_web` run in parallel with each other.

⚠️ **A worktree needs its own `_build`, not a symlink to the main checkout's.**
Mix's build lock is keyed on the MD5 of the build path *string*, symlinks
unresolved, so checkouts sharing one physical `_build` each hold a different
lock and write the same beams. Clone it: `mkdir _build && cp -Rc
<main>/_build/test _build/test` is copy-on-write on APFS (about a second,
almost no disk). A symlinked `_build` also serves the main checkout's `priv`,
so asset and browser tests see its JS instead of yours.

⚠️ `--exclude machine_global:true`, with the value. A bare `--exclude
machine_global` matches on tag *presence*, so a test that ever opted out with
`machine_global: false` would be excluded here and skipped by CI's
`--only machine_global:true` shard, and would run nowhere at all.

## Tiers

A test that needs something this machine may not have is a TIER: excluded by
default, turned on by ONE documented switch.

| Tag | Needs | Turned on by | Modules | Runs in |
| --- | --- | --- | --- | --- |
| `:machine_global` | the whole Postgres cluster to itself | on by default; excluded under `MIX_TEST_PARTITION` unless `AXONN_MACHINE_GLOBAL=1` | 40 | `prepush` own lanes, `ci.yml` own shard, `nightly.yml` unsharded |
| `:integration_docker` | a Docker daemon | probed — `docker info` answers 0 | 17 | both `ci.yml` suites, `nightly.yml` |
| `:integration_cli` | the real agent CLI | `AXONN_INTEGRATION_CLI=1` | 10 | `prepush` tier lanes (`mix test.tiers`), `nightly.yml` dispatch |
| `:integration_caddy` | a real Caddy admin socket | probed, after `docker compose --profile routing up -d` | 4 | `prepush` through `docker/run-routing-tests.sh` (`mix test.tiers`), `nightly.yml` routing job |
| `:integration_reference` | the public internet | `AXONN_INTEGRATION_REFERENCE=1` | 1 | `prepush` tier lane (`mix test.tiers`), `nightly.yml` `continue-on-error` |
| `:stripe_live` | Stripe test mode: a `sk_test_`/`rk_test_` `STRIPE_SECRET_KEY` in the repo-root `.env` | `AXONN_INTEGRATION_STRIPE=1` | 1 | `prepush` tier lane (`mix test.tiers`), `nightly.yml` `continue-on-error` when the secret is set |
| `:linux_bind_mount` | a bind mount that does not remap uids — Linux, not Docker Desktop's VM | probed — `:os.type()` is `{:unix, :linux}` | 1 | `prepush` tier lane on a Linux host only (`mix test.tiers` names it as not run elsewhere), `ci.yml` machine-global shard, `nightly.yml` unsharded |
| `:production_host` | the provisioned production host | probed — `/etc/axonn/production-host`, the file `ops/host/provision.sh` places | 14 | `ops/host/graders.sh`, on the host |
| `:playwright` | a browser driver AND the Chromium build that driver pins | probed (driver, then `browsers.json` against the registry) / `AXONN_REQUIRE_BROWSER` | 114 | `prepush` web lane (required), `ci.yml` web job |
| `:a11y` | a browser driver | `AXONN_A11Y=1` | 2 | `prepush` web lane, `ci.yml` web job |
| `:record_golden` | nothing outside the suite; it rewrites committed fixtures | `AXONN_RECORD_GOLDEN=1` | 1 | no job: run by hand to re-record the golden set, its output reviewed and committed |
| `:soak` | nothing — time | `AXONN_SOAK=1` | 1 | `prepush` web lane, `ci.yml` web job |

⚠️ **Modules counts what carries the tag, not what writes it.**
`AxonnWeb.BrowserCase` puts `@moduletag :playwright` on every module that
`use`s it, so two literal tags become 45 tagged modules. This column said 3 for
as long as it was maintained by eye: the two literals plus a sentence in
`browser_case.ex` explaining the tag, which a `git grep -l` cannot tell apart
from a tag. `Axonn.OpenspecCheck.TierTable` (in `mix openspec.check`) computes the column now, and
resolves one level of `use` to get it.

**A tier that runs nowhere is not a tier, it is a deleted test with a comment
attached.** The right-hand column exists so that stops being invisible. Two of
these rows were empty until 2026-09-03 and neither absence had a symptom:
`:integration_reference` was the only check that notices a curated site
redesigning into an unusable page, and `:a11y` had `test_helper.exs` saying "CI
must run that" beside nothing that did. Adding a tier means adding its row here
and the job that fills it, in the same change. (check: tier table)

⚠️ `:soak` is the ONE row where "Needs" is not a fact about the host, and it
is listed under the same rules rather than beside them because the rules are
what keep it honest. Every other tier answers *can this machine do it at all*;
this one answers *is a developer waiting for it on every push*. Its single
member is `AxonnWeb.Browser.StudioPreviewCanvasTest`'s two 36-stream cases
(`SC-010`, `FR-021`), 25.1s of a 285.2s `apps/axonn_web` run.

**The tag is earned by a workload with no shorter equivalent, not by slowness.**
A slow test that can make the same claim faster gets made faster; moving it here
instead is a discount, and the next slow test takes the discount too.
**Before reaching for this tag, measure what the long run is actually buying; a
constant does not need a marathon to state it.**

⚠️ The canvas pair runs in `prepush`'s web lane and `ci.yml`'s web job, not in
a nightly: it is tiered because it is load-*sensitive*, and a busy developer
machine can fail it for the machine's reasons, not the code's. The operator
chose to run it on every push to `main` anyway, beside the other lanes, because
CI cannot start a job and a tier that runs nowhere is no coverage. A soak test
that fails only under the gate's own load is recorded as a finding, not
skipped. The runs-nowhere rule binds hardest in this row, because nothing about
a missing soak run looks broken.

⚠️ `:a11y` WAS scheduled rather than required, on the strength of the ten
pre-existing defects it found the first time anything ran it. It is required
now, in `ci.yml`'s web job under `AXONN_A11Y: "1"`, and the ten did not get
fixed: every one was a rendered-appearance measurement — focus-indicator
contrast, WCAG 2.5.8 target size, reduced motion, composed contrast pairs — and
that whole class of test has been withdrawn. What the tier still holds is tab
order and keyboard/ARIA exposure, which are claims about what the surface
exposes rather than about how it is drawn.

⚠️ **`:playwright` needs TWO things, and for a long time probed one.** The
driver comes from `npm ci` against `package-lock.json`; the browser comes from
`playwright install` into a machine-wide registry
(`~/Library/Caches/ms-playwright`, `~/.cache/ms-playwright`, or wherever
`PLAYWRIGHT_BROWSERS_PATH` points), and `playwright-core/browsers.json` is the
only place that says which revision of the second the first was built against.
They are pinned in different files, by different commands, at different times.

Both halves are closed now (`install-the-browser-the-driver-asks-for`).
`mix assets.setup` runs `npx playwright install chromium --only-shell` after
`npm ci`, so `mix setup` installs what the pin asks for; and
`AxonnWeb.PlaywrightBrowsers` reads `browsers.json`, lists the registry, and
names the mismatch — wanted revision, revisions present, registry path, and the
one install command — in the exclusion banner. With `AXONN_REQUIRE_BROWSER` set
the same cause raises instead of excluding, because a skip CI can also take is
not a skip, it is a hole.

Five rules, each from a run that died:

* **Probe, do not assume.** A test that proves a sandbox is reachable is worth
  running on a developer machine, which is where an unreachable sandbox should
  be found. Probe and exclude, so a run without the dependency reports honestly
  instead of failing on an absence it never claimed to test. (unenforced)
* **`System.find_executable/1` FIRST.** `System.cmd/3` does not answer
  `{_, non_zero}` for a missing binary — it raises `ErlangError :enoent`, from
  inside `test_helper.exs`, *before* `ExUnit.start/1`. Every test in the app
  then fails to run. MEASURED: the routing container has no `docker` CLI and
  needs none; the whole proxy-boundary suite died there reporting nothing.
* **A missing dependency must not take down runs that never use it.** Same
  failure class as the agent-CLI boot guard in `config/test.exs`. MEASURED
  2026-08-23: that guard ran at boot on every node, so
  `docker/compose.isolation.yml` died in `mix ecto.setup` for want of `claude`,
  and a container whose whole subject is containment reported no census, no
  gates and no isolation checks. `ubuntu-latest` has no `claude` either. The
  check now defaults on and is turned off only in `config/test.exs`, only when
  the run has not asked for the tier; tests that need the binary still call
  `System.find_executable/1` themselves. (unenforced)
* **One switch, not two.** `AXONN_INTEGRATION_CLI=1` un-excludes the tier *and*
  turns the model guard back on, so the tier and the guard cannot disagree about
  whether a run launches the real binary.
* **Probe what RUNS, not what launches it.** A tier's switch is only as honest
  as the narrowest thing it checks. `:playwright` probed `cli.js` and reported
  "a Playwright driver and a Chromium build" — the driver existed, the build did
  not, and the tier ran anyway. When a dependency is pinned in two files, probe
  both.

⚠️ Export a credential (`export CLAUDE_CODE_OAUTH_TOKEN=...`), never inline on
the command line. `CLAUDE_CODE_OAUTH_TOKEN` is the only name the platform
reads; `ANTHROPIC_API_KEY` is deliberately not one. An inline assignment is
part of the command string, `sh` is run with that whole string as argv, and
argv is world-readable — `ps -Ao args=` prints it to any process on the host. An operator's full OAuth token reached a
session transcript exactly that way. (unenforced)

## Tracing is a switch, not a tier

`AXONN_TRACING=1` turns OpenTelemetry on (`trace-through-ash`, D45): the Ash
tracer, the Ecto and Oban handlers, and the context carried across the stage
job and the stage task. It is read once, in `config/runtime.exs`, and
`Axonn.Tracing.setup/0` attaches everything or nothing -- the same shape as
`AXONN_INTEGRATION_CLI`, so what the config says and what the node does cannot
disagree. Unset means off outside `:prod`.

It is not a tier: no test is excluded without it. The tracing tests
(`Axonn.TracingTest`, `Axonn.Tracing.RunTraceTest`) attach tracing for their
own module, receive spans through `Axonn.Tracing.Egress` wrapping
`:otel_exporter_pid`, and on exit put back whatever state the run started
with -- so `AXONN_TRACING=1 mix test` stays traced from the first module to
the last. `Axonn.TracingWiredTest` is the guard that fails if the wiring is
removed. All three are `async: false`: the tracer is application env and the
handlers are global.

## `async:` and the sandbox

Default to `async: true`. `Axonn.DataCase.setup_sandbox/1` starts the owner with
`shared: not tags[:async]`, so an `async: false` test already lends its one
connection to every process that asks the pool for one: a `Task`, a `GenServer`
or an Oban job it starts reaches the database, inside the same transaction,
rolling back with it.

**Spawning is not contention.** Two processes needing to be *at the database at
the same instant* is. That distinction is the whole of the `:real_schemas`
criterion, which is stated in full in `data_case.ex` and summarised here:

* A module earns `@moduletag :real_schemas` only when it asserts on behaviour
  needing **two or more simultaneous distinct connections** — advisory locking,
  transaction isolation, a write conflict one connection would serialise away.
* It costs a ~20ms committed-state teardown sweep per test, and it forces
  `async: false`. `DataCase` raises on `:real_schemas` + `async: true`, because
  the mode and the truncate are repo-**global**: every concurrently running test
  loses its isolation and its rows, and fails somewhere else.
* Name and shape do not decide it. `AdmissionConcurrencyTest` reads exactly like
  `EventSeqConcurrencyTest` and does not need the tag: its read-to-write window
  is a `Process.sleep/1` *outside* the connection, so every claimant reads before
  any writes however many connections there are. (unenforced)

Because the suite runs concurrently, identity attributes in tests need globally
unique values — not `"test@example.com"`.

## Build fixtures through `Generators`

Build a test's rows through `Axonn.TestSupport.Generators` (`project/1`,
`environment/1`, `thread/1`, `artifact/1`, `deployment/1`,
`domain_registration/1`, `studio_scope/1`). Each goes through the resource's
real create action, takes overrides, and draws unique identities, so a new
required attribute is fixed once there instead of in every file. When no
builder fits, add one to `Generators`, not a `defp` in the test. Call
`Axonn.Studio.create_project/2` or `create_environment/3` directly only when
that call, or its telemetry and rail broadcast, is what the test is about.

## Tenant isolation is generated

Do not write a test that seeds a row for one tenant and reads, updates or
destroys it as another. `Axonn.Resource.Test.Isolation`
(`packages/axonn_resource/test/support/`, `platform/FR-005` to `FR-007`)
derives those cases from each resource's tenant policy, and
`apps/axonn/test/platform/isolation/` runs them for every configured
domain, async. A new tenant-scoped resource is covered the moment its
domain is configured; `CompletenessTest` fails when one is not, until it
gets a case or an exception. (check: apps/axonn/test/platform/isolation)

Exceptions live in `Axonn.TestSupport.Isolation.exceptions/0`, each with a
reason, keyed by resource or `{resource, kind}`. Add one only when the kit
cannot judge the resource (a non-column check, a row it cannot seed); write
the cross-tenant test by hand for that resource instead. A hand-written
tenancy test that asserts more than the row (a count, an event, a refusal's
shape, a Studio surface) stays.

Run them: `cd apps/axonn && mix test test/platform/isolation`.

## What makes a test evidence

Principle IX in one line: a test is evidence only when its expected result comes
from somewhere other than the implementation it judges. Three consequences the
`config.yaml` rules state and this section details.

**A test file names what it defends.** Each `*_test.exs` is in one of three
states. *Pinned*: its `describe` or test names carry the id of the live
requirement or scenario it grades (`accounts/FR-004/S1`), or it carries a
`scenario:` tag. *Guarded*: no requirement id is the right home, so the line
after its `use` says in one line what it defends: `# guards: <sha>, <the
defect>` for a regression guard, `# guards: <the tool's contract>` for
tooling, `# guards: <cap> requirement: <title>` for a requirement with no id,
and `# guards: unstated -- <rule>` for behavior no requirement states yet, which
waits for a change that adds one. *Deleted*: a pinned sibling catches the same
fault, proven by one injection that turns both red; a security, tenancy or data
test is never deleted this way. `mix lint.comments` fails a test file in none of
the three, on the files a commit touches and over the whole tree before a push
to `main`. (check: lint.comments)

**Properties over examples.** No dependency work is needed — `stream_data`
arrives transitively with `ash` in every app and is declared directly in
`axonn_web` — so `use ExUnitProperties` is available wherever you are already
writing tests. Behavior you can phrase as "for all
X, Y holds" — normalization, ordering, idempotence, round-trips, quota
arithmetic, hostname and slug handling — is a `property`, not a table of
examples. An example table is satisfiable by an implementation that memorized the
table; a generator is not. `apps/axonn/test/axonn/routing/hostname_normalization_test.exs`
is the counter-case and says why in its own moduledoc: where the interesting
inputs are a small hostile alphabet, a seeded loop beats a generator. Say that in
the test when you choose it.

**Fault injection is per change, and a tool does it.** Before a task is done,
`mix mutate` breaks the logic the task authored and runs the tests that load
it. `mix mutate --function Mod.fun/2` (or `--file`, `--module`, or nothing for
the diff against `main`) plans one mutant per site of nine operators
(comparison, arithmetic, boolean, guard, default return, pipe stage, tag swap,
literal, branch), runs a baseline of the test files whose closure holds the
file, then each mutant compiled over the original through `AXONN_MUTANT` in
its own process group under a timeout. The source tree is never written. It
prints survivors and counts; `--dry-run` prints the plan and how many test
files load each file. A survivor means the suite is asserting your
implementation rather than the requirement, and the fix is a better oracle,
not more coverage. It runs on demand only, never in a gate: a run can take
minutes. `--report` writes each module's counts and score to
`_build/mutation/report.json` for a trend.
`mix mutants.check` fails `mix verify` when a behavior-changing task is ticked
with no record. Read what it catches precisely: a missing *record*, not a
missing injection. No parser can tell those apart, which is why the record is
written by `mix mutate` from a mutant it watched die. (check: mutants.check)

**The record grammar.** The injection happens in a working tree nobody keeps, so
the record in `tasks.md` is the only trace it left, and it has a fixed shape a
parser reads rather than prose a reader judges. Two lines, indented under the
task they belong to, written by `mix mutate --function Mod.fun/2 --record
<change>/<task>` from the first killed mutant (or the one `--mutant <id>`
names); recording twice replaces the pair:

```
- [x] 3.2 Reject a hostname label longer than 63 characters
  Fault-injection: apps/axonn/lib/axonn/routing/hostname.ex -- flipped `<=` to `<` in label_ok?/1
  Caught-by: apps/axonn/test/axonn/routing/hostname_test.exs:41 -- "rejects a 64-character label"
```

`Fault-injection:` names a path in the tree and, after ` -- `, the edit you made
to it — the mutant, specific enough that a reader could reproduce it. `Caught-by:`
names the test file, optionally `:line`, and after ` -- ` the test's name. Both
keys are hyphenated so the key itself holds no space, and both use ` -- ` rather
than a colon as the separator: the one-line form of this grammar also lives in
`openspec/config.yaml`'s `rules.tasks`, and a plain YAML scalar cannot contain
`": "` — a lesson this repo learned by breaking the file on 2026-09-03.

Record the fault that the test actually caught. A survivor is the finding,
not a false start: fix the oracle and record against the strengthened test,
or turn it into an open task with `--to-task <change>`, or accept it with
`--accept <change>/<task> --mutant <id> --reason <why>`, which writes a
`Survivor-accepted:` line and refuses an empty reason. A hand-written record
for a mutant no test ran against is the ritual this grammar is most exposed
to; a record `mix mutate` wrote names the test it watched fail.

**Behavior-changing is the default; the marker is an opt-out.** A task that
needs no record says so, with a reason, anywhere in its own block:

```
- [x] 2.1 Define the record grammar in one place and point at it from the
  other {no-behavior: prose and one config rule; no logic to inject a fault into}
```

`mix mutants.check` reads that marker and nothing else about intent. The
direction is the whole decision, so it is worth stating why: an opt-IN marker
(`{behavior}` on the tasks that change behavior) is forgettable **in silence** —
forget it and the task needs no record, which is exactly the hole the gate
exists to close. Forgetting an opt-out costs a red gate instead. The reason is
mandatory, and an empty one is its own finding, so the opt-out cannot decay into
a reflex suffix. The alternatives it was chosen over are in
[`measurements.md`](measurements.md).

**Browser tests assert business process, not appearance.** The suite in
`apps/axonn_web/test/axonn_web/browser/` runs `phoenix_test_playwright` against
the real product. What it asserts is the journey a user actually runs — sign in,
create the organization, send the brief, watch the frame arrive, edit the element
— stated as acts and the state the product must claim after each act. What it
must not assert is a picture. Golden screenshots and pixel diffs were ruled out
by the `studio-surface-system` proposal and stay ruled out: they go red on a font
rendering shift and stay green on a flow that no longer works, so they cost
attention where there is no defect and spend none where there is. (unenforced)

⚠️ The replacement WAS conformance against a published value — the token
snapshot, a computed style, measured geometry, a WCAG threshold — and a suite of
modules read rendered appearance that way. That whole class has been withdrawn:
a browser test here now asserts what the system DOES (state, data flow, keyboard
operability, focus order, ARIA exposure, persistence, streaming, timing) and
never how it is drawn. A rendered-appearance question belongs in `mix
design.lint` and in the source of the tokens, not in a test that measures a
pixel. (check: apps/axonn_web/test/axonn_web/browser/appearance_discipline_test.exs)

**A browser test reads the document and the accessibility tree.** It finds a
control by its role, label or id, and asserts text, attributes, `data-state`
and focus. A file that must read style anyway (`getComputedStyle(`,
`getAnimations(`, `.styleSheets`, `transitionDuration`) carries a
`# reads-style: <reason>` line under its `defmodule` saying why: fidelity to a
value the design publishes, focus visibility, a control shown or hidden, or a
wait that grades nothing. "It looks right" is not a reason.
`apps/axonn_web/test/axonn_web/browser/appearance_discipline_test.exs` scans
the browser, promoted and support trees, and fails naming any file that reads
style without that line. (check: apps/axonn_web/test/axonn_web/browser/appearance_discipline_test.exs)

**Flake is a defect in the test.** A browser test that fails intermittently is
not a slow machine, it is a missing predicate. Wait on the state the product will
be in, never on a sleep, a retry-to-green or a raised timeout — those convert a
real signal into a slower green. Where the predicate genuinely cannot be stated,
delete the assertion and say so, rather than leaving a test the team learns to
re-run. `apps/axonn_web/test/axonn_web/browser/agent_chat_preview_journey_test.exs`
and `apps/axonn/test/axonn/design/variant_selectability_test.exs` carry the
worked examples in their moduledocs. (unenforced)

## A guard is only a guard once you have watched it fail

Green proves nothing. Before you keep a test that exists to catch something:

* **Run it against a deliberately wrong implementation.** That is how the three
  surviving `:real_schemas` modules were kept and the other 104 released —
  naive read-then-write allocation, `ArbitrateSingleUse` rewritten to re-read,
  `skip locked` dropped from `FairEngine`. Prose could not decide any of them.
* **Perturb every input, not the first.** A digest guard that mutates input 1 of
  3 passes while inputs 2 and 3 can move freely.
* **Grade the artifact, not the source that produced it.** Read what a generator
  *generates* (`Scaffold.file_set/3`), never a regex over the generator's module
  attributes: the second one passes when generation is broken. (unenforced)
* **Put the guard in the fast tier.** A guard that only runs under
  `:machine_global` fires after the mistake has shipped.
* Derive a fixture's identity from a digest of its inputs rather than writing a
  version by hand — and then remember that *every byte* of a digested file is
  load-bearing. A comment edit in a digested Dockerfile renames the image and
  orphans every measurement recorded against the old tag.

## Test a pipeline with the engine's kit

A test of what a pipeline does states the pipeline, the replies its roles
give and what it expects; the kit (`apps/axonn/dev/test_kit/`,
`agents/FR-445`–`FR-449`) builds the rest.

A pipeline test sits in one of three tiers (`agents/FR-474`), the
cheapest that can see its subject:

1. **Decision.** What a role makes of one reply (grounding, accept or ask,
   a re-ask, a refusal) is `decide(role, reply, input)`: the role's own
   `decide/2`, with no run and no database. The engine calls the same
   function inside the stage.
2. **One stage.** What a stage writes beyond its decision (a row, an
   event, the job it queues) is `run(pipeline, instruction, from: role,
   until: :next, ...)`: one role's stages, stopped before the next role.
3. **Path.** A hand-off, a gate decided and resumed, a retry, an
   escalation: a full kit run, one test per path, bound with `until:`
   when its subject ends at a hand-off.

* **Case.** `use Axonn.Engine.Test.Case, async: true` checks out the
  sandbox, binds all six engine ports to their fakes for this test and its
  tasks, and gives `scope`, `tenant` and `project`. The kit names no app
  module: the sandbox, the tenant and the project come from the
  `Axonn.Engine.Test.Glue` the app names under `config :axonn,
  Axonn.Engine.Test, glue:` (`Axonn.TestSupport.EngineTestGlue`).
* **Decide.** `decide(:planner, reply, pass: :brief, input: %{...}, plan:
  %{...}, known: %{...})` returns the role's decision: `{:ok, output}`,
  `{:reask, detail}` or `{:error, outcome, detail}`. `reply` is a map or
  the model's text; `phase` is `:execute` unless given. A role with no
  decision of its own accepts the reply unchanged. A test of this tier
  uses `ExUnit.Case` and imports `decide: 3`.
* **Script.** `script(:planner, [reply, ...])` sets a role's model replies
  in order. A map reply is the role's structured output; a turn past the
  script raises naming the role and the turn. An unscripted role gets the
  fake's fixed reply.
* **Run.** `run(Axonn.Build.Pipeline, instruction, scope: ctx.scope,
  route: :app_feature)` admits the run and drains it in the test's process
  until it ends or parks. The `Report` holds `run`, `stages`, `verdicts`,
  `gate`, `artifacts` and `events`. `answer(report, decision)` decides the
  open gate and drains again; after a gate decided through the product's
  own module (`AcceptanceAnswers.answer/3`, `Gates.expire/2`),
  `resume(report)` drains and reads again.
* **Stop at a hand-off.** `run(pipeline, instruction, until: :coder, ...)`
  stops the drive before any stage of `:coder` starts. Its job stays
  queued and the report's `stop` is `{:until, :coder}`. `until(:coder)`
  sets the same bound for every later drive in the test (`answer`,
  `resume`, `signal`, `tick`); `until(nil)` clears it. A run that ends or
  parks first stops as it would without the bound, and `resume/1` without
  a bound runs the queued stage.
* **Run one role.** `from: role` (or `{role, pass}`) admits the run at
  that role's stage instead of the route's start; `input:` is merged into
  that stage's input. `until: :next` stops before the first stage of any
  other role, with `stop` `{:until, next_role}`.
* **Admit first.** `admit(pipeline, instruction, opts)` takes `run/3`'s
  options and queues the route's first stage without draining it, for a
  test that prepares the run's world (a design brief, a held row) before
  `resume(report)` drives it.
* **Flows.** `run(flow, input_map, scope: scope)` is `start(flow, input,
  opts)` then a drive: `start/3` admits the flow's run on a fake engine
  clock (`Axonn.Engine.Clock.Fake`) bound to the test unless one already
  is. `signal(report, name, payload)` sends the run a signal and drives it
  on; `tick(report, ms)` moves the clock `ms` on and drives the jobs now
  due, a wait's next check and a stage's snooze alike.
* **Why it stopped.** Each drive drains `:stages`, `:run_reconcile` and
  `:experiments`, and the report's `stop` says why it ended: `:ended`
  (the run is terminal), `:gate` (parked at `report.gate`), `:signal`
  (waiting with nothing scheduled), `:timer` (a job waits for the
  clock; `tick/2` it) or `{:until, role}` (the next stage is the bound
  role's). Anything else raises, naming the run, its state,
  its stage and the jobs left: a drive past 50 rounds, one still running at
  its deadline (30 s, or `within(ms)` for the rest of the test), or one
  that ran out of work with none of those reasons. Without a fake clock a
  stage snoozed at the stage cap is retried every 25 ms until the
  deadline; with one, it is a `:timer` stop.
* **Adapters.** `config/test.exs` names the fakes. `Axonn.DataCase`,
  `ConnCase` and `BrowserCase` bind the platform adapters by name; a plain
  `ExUnit.Case` that drives one binds it with `Axonn.Engine.Test.bind/2`.
* **Coverage.** `mix engine.test.coverage --pipeline Axonn.Build.Pipeline
  [files]` lists the stages, gates, artifacts and checks no kit test
  reached.

`apps/axonn/test/axonn/build/acceptance_answers_test.exs` is the worked
example.

## Examples and contracts

An action states what it promises in its resource, and its tests are
data beside it (`verification/FR-001`–`FR-011`).

**Declare.** Add `Axonn.Resource.Verification` to the resource's
extensions and a `verification` section:

```elixir
verification do
  outcomes :withdraw, [:ok, {:invalid, :amount}, :forbidden]
  ensures :withdraw, {Ledger.Checks, :balance_dropped?}
  untested :refund, "exercised only through the billing provider's sandbox"
end
```

`ensures` names `fun(result, changeset)` (or `(result, query_or_input)`
for read and generic actions), a boolean on data already loaded. In test
a broken one raises `Axonn.Verification.Violated`; in prod it is recorded
as an `Axonn.Verification.Violation` row and the action's result stands.

**Write the companion.** One `*_examples_test.exs` per action, under
`apps/axonn/test`, one `example` per declared outcome:

```elixir
defmodule Axonn.Billing.LedgerWithdrawExamples do
  use Axonn.Examples, for: {Axonn.Billing.Ledger, :withdraw}

  example :withdraws do
    given ledger: {Axonn.Billing.Ledger, balance: 10}
    on :ledger
    input amount: 3
    expect %{balance: 7}
  end

  example :refuses_an_overdraft do
    given ledger: {Axonn.Billing.Ledger, balance: 1}
    on :ledger
    input amount: 3
    outcome {:invalid, :amount}
  end
end
```

- `given name: {Resource, attrs}` seeds a row in the example's tenant
  without running an action; missing `belongs_to` parents come from the
  `Generators`. `on` names the row an update or destroy runs on.
- `actor` is `:member` (default), `:platform_admin`, `:anonymous`,
  `:other_tenant` or `:operator`. A tenant-isolated resource needs an
  `:other_tenant` example, and an operator-access one an `:operator`
  example.
- `outcome` is `:ok` (default), `:forbidden` or `{:invalid, field}`.
  `expect` matches a map as a subset and a list element by element.
- `fakes [{Port, script}]` scripts a port's fake (`config :axonn,
  Axonn.Examples, fakes:`) for that example only. A companion that
  scripts fakes runs `async: false`: each example resets every fake.
- `{:given, name, field}` in a `given`'s attrs, `input`, `state` or
  `expect` stands for that field of the row `name` (or of `:tenant`,
  `:actor`) once built, so two rows share an environment.
- Pin every attribute the subject reads. The seed generator fills an
  unset one at random (`released_at`, `inserted_at`, `verified_at`).
- A flow step's outcome is its return; a branch's or a wait's is the
  arm. A wait's arms are its next step, its `on_deadline` step and
  `:waiting`; `waited ms` sets how long it has waited.

The build refuses a companion that misses a declared outcome or a
required actor, naming each one. Each example is one test tagged
`subject: "Axonn.Billing.Ledger.withdraw/withdraws"`.

**Choose the tool.**

- An action's paths: an example per outcome.
- A rule over many inputs: an `ExUnitProperties` property in the
  companion, which is an ordinary ExUnit module.
- A pure helper: a doctest. Anything an example cannot state (a
  browser, a timing, a process crash): a plain test with a requirement id.

**The `setup` escape.** `setup {Module, :fun}` receives the built map
(`:scope`, `:tenant`, `:actor`, each given row) and returns it changed,
for state the `given` form cannot build. The suite counts escapes
(`Examples: n, setup escapes: n, untested: n` at its end), so their
growth shows.

**`untested`.** An action with no examples states why. The reasons are
counted against `apps/axonn/untested.ceiling`; a ceiling falls freely and
rises only by a committed edit.

**What the gates check.**

- `mix lint.examples` (precommit on the diff, prepush on the tree): a
  changed action of a verified resource has a companion or an `untested`
  reason.
- `mix lint.tautology`: no `ensures` check and no `expect` runs the action
  it checks; restate the expected value instead.
- The overlap registry: a test's key is its `subject` or `scenario` tag,
  and two tests never share one. Under `prepush` a duplicate key outside
  `apps/axonn/overlap.baseline` fails the run; merge or re-key the tests.
  An unkeyed test is counted, never failed. (check: apps/axonn/dev/test_kit/examples/formatter.ex)
- The suite's end lists declared outcomes no loaded companion covers.

These close ADR 0009's "test linking" follow-up for actions. Flow steps
join the same kit with `Axonn.Engine.Flow`.

## Recording and replaying a run

A run's `executor_mode` (`agents/FR-419`–`FR-423`) is `:live` by default.
`:record` keeps each executor call's reply and workspace effects as an
`:executor_recording` artifact under the call's request key; `:replay`
(admitted only with `origin: :replay`) serves those recordings and never
calls the executor. A call whose key has no recording ends the run with
`:recording_missing`; the terminal event's `detail` names the key, the
nearest recorded key and the components that differ (`request` for a changed
prompt). A replayed invocation has `origin: :replayed`, reports the recorded
cost, never opens a budget call and is left out of `tenant_spend`. (unenforced)

* **Record.** `mix axonn.experiment.replay --mode record` admits each pair's
  runs in `:record`; `--mode recorded --from REPLAY_ID` replays one at zero
  estimate. In a test, `Axonn.Engine.Test.RecordedRuns` drives a planner run
  on `CountingExecutor` in either mode.
* **Export.** `mix axonn.recordings.export REPLAY_ID --to DIR --reason WHY`
  writes `DIR/<item>/<arm>/<operation>-<ordinal>-<digest>.json` and a
  manifest beside them (each run's spec and recorded outcome). It refuses a
  replay with a run outside the house tenant, and one whose recordings hold a
  line on the `Recording.Secrets` deny-list, naming each, and writes nothing
  then.
* **Re-record.** A changed prompt, executor version or input changes the key,
  so its replay ends `:recording_missing` with the components to blame. Record
  the golden set again with a house-tenant `record` replay, export it over the
  old fixtures, and review the diff for tenant content before committing.
* **Golden set offline.** Sets live in
  `apps/axonn/test/fixtures/recordings/golden/<set>/v<n>/`;
  `Recording.replay_fixtures/2` replays the newest version with
  `network: :deny`, and `apps/axonn/test/eval/golden_set_offline_test.exs` runs every set
  with no credential. `AXONN_RECORD_GOLDEN=1 mix test
  test/eval/record_golden_test.exs` (from `apps/axonn`) rewrites the `recorded-planner` set.

Committed single-stage fixtures live in `apps/axonn/test/fixtures/recordings/`
and play through `Axonn.TestSupport.RecordingDriver`.

## Clean up what escapes the transaction

`on_exit` covers every ending ExUnit controls and none of the endings a
developer produces. `System.cmd/3` runs `docker` as a client of a daemon that
outlives it, so a beam killed at the shell leaves the container: `on_exit` is
not skipped so much as never reached. (unenforced)

So anything a test creates outside the transaction needs a **sweep at suite
start** as well as an `on_exit` — and the sweep has two rules:

* **Narrower than the label.** `ex_sandbox.mechanism=docker` also matches a
  developer's own running sandboxes. The discriminator is a workspace mount
  under `System.tmp_dir!/0` plus an age floor, so a concurrent `mix test` on the
  same host stays outside it. A blanket `docker volume prune` on the host that
  measured this would have destroyed three other projects' data directories.
* **It must not fail the run.** A green suite reported as a failure because a
  volume could not be removed is worse than the leak it closes. (unenforced)

## Measure; never assert a speed

* Record numbers as `MEASURED <date>` with the host, next to the code they
  justify. A comment saying something is slow is worth nothing next year.
* Baseline in a **detached worktree at the commit you are comparing to** when
  your own branch already touches the thing being measured.
* **Never lower a timeout to lock in a speedup.** `@timeout 900_000` is a
  ceiling for a pathological run, not a target; tightening it converts every
  future slow run into a failed one. (unenforced)
* Concurrency is not free speed and is measured like everything else: browser
  cases are capped at `max_cases: 6` because 28 of them queue behind one
  Playwright driver — 11 failures at 28, none at 6, for 90.7s against 85.1s.
  `--partitions` against one shared Postgres cost a cross-partition
  data-destruction bug; a partition is safe only as its own `mix test`, which
  takes its own container (`mix test.lanes`, `docs/agents/gates.md`).

## Two things that are never the answer

* **A failure outside your change's scope belongs to the change that owns it.**
  Baseline against `main`, prove the failure pre-exists (a detached worktree at
  HEAD with none of your work applied), report it, do not fix it. See
  `baseline-and-collisions.md`. (unenforced)
* **Never weaken a test to make a gate pass.** No deleted tests, loosened
  assertions, regenerated snapshots or `--no-verify`. When a guard fails after
  you widened what it guards, widen the *guard* — the tag test grew to follow
  `bake_inputs/0` rather than shrinking to accept the new digest. (unenforced)

## What actually bounds a hung test

MEASURED 2026-09-15 on a developer host, because none of this is written in
ExUnit's docs where you would look for it.

* **The default ceiling is 60 000 ms and nothing here changes it.** Neither
  `test_helper.exs` passes `timeout:` to `ExUnit.start/1`. The only
  `@tag timeout:` in the tree is `900_000` on six `:integration_docker`
  modules. That default is not tight, and it does not need to be: the slowest
  test in `apps/axonn` outside a tier is **8.7s**, and the slowest in
  `apps/axonn_web` is **14.9s**. Six times the headroom is a ceiling working
  as intended — see "Measure; never assert a speed". (unenforced)
* **`setup_all` is not bounded by the tag at all.** A module with
  `@moduletag timeout: 300` whose `setup_all` slept 1 000 ms **passed**. The
  tag bounds the test body; a hang in `setup_all` has no ExUnit ceiling, which
  makes it the one place in a suite where "it eventually came back" is the only
  mechanism there is.
* **`trace: true` sets the timeout to `:infinity`** — and `--slowest N` implies
  `--trace`. So every profiling run, and anything that turns trace on, runs
  with no ceiling whatever the tags say. Profile with an external wall clock,
  not with faith.
* **CI carries its own ceiling now.** All nine jobs across `ci.yml` and
  `nightly.yml` declare `timeout-minutes`; before 2026-09-15 none did, so a
  hang held a runner for GitHub's 360 minute default. Those numbers are
  ceilings set several times above the measurement, not targets, and the rule
  against tightening a ceiling to lock in a speedup applies to them too.

* **A wall clock covers both holes now.** `Axonn.TestSupport.Watchdog` is
  registered as an ExUnit formatter in both `test_helper.exs` files, so it sees
  the suite's events and neither hole is in its way: a run still making
  progress resets its timer, a run that has stopped prints what last started
  and halts. Its ceiling is the longest per-test ceiling the run can
  legitimately reach — 900 000 ms, or 1 800 000 ms under
  `AXONN_INTEGRATION_CLI=1`, which is the same switch that un-excludes the
  tier holding the 1 800 000 tag. `AXONN_TEST_SILENCE_MS` overrides it for one
  run; `0` turns it off.

The consequence worth remembering: **inside `setup_all`, and under `--trace`,
ExUnit will not stop a hung run — only the watchdog and the CI job timeout
will.**

## Traps

* `Code.eval_file` on a `mix.lock` gives **atom** keys and one deprecation
  warning per entry (37 of them). Scan it with
  `~r/\{:hex,\s*:([a-z_0-9]+),\s*"([^"]+)"/` instead.
* `test/support/` is compiled only under `MIX_ENV=test`. Nothing in `lib/` may
  reference it.
* `mix prepush` recurses the umbrella and `apps/axonn`'s helper ends by putting
  the pool in `:manual`. A later app's helper seeding on a connection it does not
  own raises `DBConnection.OwnershipError` *before* `ExUnit.start/1` — so that
  app's tests never ran under the gate while passing when run alone. Set `:auto`
  around a seed and put the mode back. (unenforced)
* Test support that stands in for a pipeline step must do what the step does.
  `ReferenceReady` opening a designer stage the real worker opens *create-or-
  resume* is why two tests stopped racing a unique index to create it. (unenforced)
* A production tag, image name or route is not an arbitrary string to reach for
  when a test needs one: it makes `git grep` report a pin that nothing pins.
* An `apps/axonn_web` failure that names a different module every run is the
  host's load, not the page. MEASURED 2026-09-10 over four full runs on one
  Mac: three failures, then five, then four, then two, with **no module in
  common between any two of them**, and every module green when run alone --
  five times in a row for the last pair. Six Chromium contexts (`max_cases: 6`)
  driving a real endpoint, and a concurrent `apps/axonn` run makes it worse.
  So before believing a red `apps/axonn_web` module, run that module alone; and
  before fixing it, check whether the previous run blamed a different one.
  Raising `await_page/4`'s patience is not the fix -- it was tried at 20 s and
  the failure count did not move, because `whenTrue` re-tests at every settle
  point and a predicate that is false at 10 s is still false at 20 s. The two
  shapes it takes are a `whenTrue` timeout reading `probe mutations: 0` on a
  page that mutated freely elsewhere, and a submit refused for
  `:no_conversation` that leaves `list_runs_for_thread` answering `[]`.

  ⚠️ AMENDED 2026-09-13. Load is why those failures *move*; it was never why
  they happen. Both shapes above, and an `Ash.Error.Forbidden` saying the
  scope's tenant does not own a run it does own, were one mechanism: a process
  that outlives its test is mid-query when the test's sandbox owner exits,
  Postgrex retires the connection (`owner #PID<...> exited`), and every later
  read on it fails. The outliving process was `Studio.Workspace.Watcher`,
  whose debounce flush shells out to git for hundreds of milliseconds and then
  reads the occupying run. The six ownership checks turned that failed read
  into `nil` and `nil` into a policy denial, which is why three instrumented
  full runs found nothing. Fixed by `Axonn.DataCase.drain_long_lived_readers/0`
  and `Axonn.Engine.Checks.owner_of/3`; the full `apps/axonn_web` suite has run
  1397/1397 twice since. **Run the module alone before believing it, still —
  but a repeatable red module is now evidence of a real defect, not of load.** (unenforced)
* A long-lived process that reads the database is a teardown obligation, and
  the list of them has been wrong at every length it has had. Add one and it
  must go in `Axonn.DataCase.drain_long_lived_readers/0`, which is public for
  exactly one reason: `AxonnWeb.BrowserCase` runs its own `start_owner!/2` and
  never passes through `DataCase.setup_sandbox/1`, so a reader drained in the
  non-browser teardown alone keeps leaking in the tier most likely to have
  started it. MEASURED twice — 2026-09-02 for the design recorder, 2026-09-13
  for the workspace watcher. (unenforced)
* Terminating those children is scoped to **orphans**, read from outside with
  `Process.info(pid, :monitors)`. The supervisors are node-global and `async:
  true` modules run side by side, so an unconditional per-test terminate
  reaches into a concurrently running test — the same defect class as the
  repo-global `:real_schemas` mode. Reading monitors from outside is also the
  only way that survives a git-wedged watcher, which would never answer a
  `GenServer.call`. The unconditional stop lives in `sweep!/0` alone, where
  `refuse_async!/1` has already forced `async: false`. (unenforced)
* `Axonn.Design.Variant.Recorder` is a boot singleton, so it can hold at most
  one sandbox allowance at a time and under `async: true` it held none. FIXED
  2026-09-14: the caller's `$callers` chain travels with `record/2`,
  `record_revision/2` and `resume/2` and is reinstated around the write, and a
  chunk — which arrives with no caller at all — uses the chain kept on its
  entry at subscribe time. An `allow/3` from the test could not have done it:
  one singleton holds one allowance and `async: true` asks for several at
  once. MEASURED over one umbrella run, before and after: `cannot find
  ownership process` 14 → 8 (the 8 that remain name `(:erlang)`, not this
  module) and `variant ... is streaming without a durable row` 6 → 0.
* `mix test --only playwright` **un-excludes `:integration_cli`** along with
  it, and **`--exclude integration_cli` does not stop it.** `--only <tag>` sets
  `include: [tag], exclude: [:test]`, and an `include` that matches a test
  overrides every `exclude` — so for the two browser modules tagged both
  `:playwright` (through `AxonnWeb.BrowserCase`) and `:integration_cli`, the
  extra `--exclude` is a no-op. MEASURED 2026-09-15: that exact command ran
  `AxonnWeb.FullFlowLiveCliTest` against the real binary for about five
  minutes. This note previously prescribed the `--exclude` as the remedy; it
  was wrong, and no arrangement of tags is right, because a module tagged into
  an included tier cannot be excluded back out.

  The constraint is enforced at the spawn instead.
  `Axonn.Engine.Roles.Model.Delegated.Cli` refuses to launch the **default**
  command in `MIX_ENV=test` unless `AXONN_INTEGRATION_CLI=1`, and raises saying
  so; a substituted binary (what `delegated_cli_driver_test.exs` launches) is
  untouched. `delegated_untiered_launch_test.exs` grades both halves. So
  `--only playwright` is safe to run: the CLI modules inside it fail loudly
  rather than spending anything. To run the tier on purpose, export
  `CLAUDE_CODE_OAUTH_TOKEN` and use `AXONN_INTEGRATION_CLI=1 mix test --only
  integration_cli`.

