# Lagrange platform code-quality review — 2026-11-27

Read-only: nothing was edited or run. 9 parallel reviewers by package group plus a cross-cutting pass; key findings were re-checked by hand (marked ✅). "(inferred)" means it follows from reading the code and was not reproduced.

## 0. Numbers

| | |
|---|---|
| lib (.ex/.heex) | 336k lines, 2253 files, 206 mix tasks |
| tests | 275k lines |
| documentation in lib | ~45k lines of `@doc/@moduledoc`, ~9.5k lines of `#` comments, ~570 `# ⚠️` (engine 290, hosting 144, storage 81) |
| `System.cmd("git"` in lib | 180 calls; ~62 private `defp git/…` with 6 different return shapes |
| `@callback` | 464 in 89 files (most are legitimate extension ports) |
| env reads outside Config modules | ~58 places in 15 packages |
| largest modules | `loop/runner.ex` 3582, `gatehouse/tests/lanes.ex` 2457, `loop/watch.ex` 2064, `lagrange_app/probe.ex` 1956, `mix/tasks/lagrange.loop.ex` 1937, `gatehouse/gates.ex` 1802, `engine/flow/runner.ex` 1469 |

Estimated reducible volume: **~25–35k lines (8–10% of lib)**:
- ~12–18k — narrative (comments, ⚠️, bloated moduledocs) that the conventions themselves forbid;
- ~5–7k — expired upgrade steps and compat code (`lagrange_platform`, Axonn shims, `lagrange.install`);
- ~6–9k — structural deduplication.

---

## 1. Bugs and holes (fix first, each with a failing test before the fix)

### 1.1 Money
1. ✅ **Credit-pack confirmation and refund go through the wrong provider, not the one that took the payment.** `lagrange_billing/.../credit_packs.ex:141` — `Payments.confirm(ref, orders())` without `provider:`, and `Payments.configured/1` (`payments.ex:194`) takes the default provider. The same holds for `effects/refund_credit_payment.ex:11` and `subscriptions.ex:945`. With more than one provider: a paid pack is not credited (AmeriaBank sends no notifications), and the refund fails on all 8 attempts. Fix: pass `provider:` (~6 lines).
2. ✅ **A Stripe refund for a renewal always fails.** `lagrange_payments/stripe.ex:124` `refund/3` always calls `retrieve_session`, but the renewal ref is a `pi_…` (PaymentIntent). Meanwhile `providers/stripe.ex:80` handles the `pi_` prefix in `payment/1`. Fix: branch on the prefix.
3. **Overage and forced charge at renewal are computed by calendar month, not by subscription period** (inferred from the code). `subscriptions.ex:618-640` → `PeriodStanding.of` → `billing.ex:202-216`: at renewal time the condition `current_period_end > now` is false, and the fallback fires. `CreditPacks.drawn` meanwhile reads the subscription period key. Risk of a double charge.
4. **AmeriaBank:** `ameriabank.ex:151` applies the "whole drams only" rule to all currencies, so USD 10.50 is rejected. The exponent is hardcoded as `"AMD"`. A repeated partial refund returns `{:refunded_elsewhere,_}` because billing does not pass `:refunded`.
5. **Price goes through a float**: `model_access/api.ex:381,429` → `consumption.ex:264`.
6. **AI gateway soft limit**: `hosting/ai_gateway.ex:179-187` reads the balance first, then calls the model, with no atomic reservation. The same module embeds its own model menu and its own metering path (no USD `:requests` row, cache tokens are lost).

### 1.2 Gates (false-green precommit)
7. ✅ **A retried Mix step after a build race passes without running.** `gatehouse/steps.ex:448` uses `Mix.Task.run`, and a repeated call in the same VM returns `:noop`. `gates.ex:575` maps `_ -> {:ok, nil}`, so `compile` "passes" after the race. The same catch-all lets `:error` and `false` through. Fix: `Mix.Task.rerun` and a non-ok outcome for `:noop/:error/false` (~5 lines).
8. ✅ **`tasks.md` is parsed six ways, and the parsers disagree.** `archive_ready.ex:85` counts only `" "` as open, so `[~]` is invisible and a change looks ready to archive; `task_ledger` loses such a task. Fix: route all places through `Tasks.line/1`. *Already covered by the approved `read-every-task-line-through-one-parser`.*
9. **The two OpenSpec check registries have diverged.** `ops/lib/gates.ex:274-455` lacks ChangeFolder, Store.Journals, Freeze, InferredDependencies and DesignBytes, and `preset_coverage_test` does not catch it. The product `mix gatehouse.openspec.check` runs without a cache and sequentially.
10. **"Changed paths" is computed five ways**; `risk.ex:80` and `quarantine.ex:300` hardcode `origin/main` instead of `Base.ref`.
11. **ProjectKey** selects dev-dependency files with a `defmodule` regex and does not see `alias Foo.{Bar}`/`use`, so a stale "cached" is possible (inferred).

### 1.3 Reliability and processes
12. ✅ **`Agent.Cli.collect` (`loop/agent/cli.ex:248`)** waits in `receive` without `after`: a hung CLI blocks the loop forever. `stop/1` sends TERM only to the direct child (under `:as` that is `sudo`). `Task.shutdown(:brutal_kill)` on top of `System.cmd` (`after_landing.ex`, `steward.ex`, `hosting/beam/remote.ex`) leaves the OS process alive. External commands run without a timeout: `pg_dump/psql/pg_restore`, `docker`, `cp`, product shell hooks. A ready pattern already exists: `loop/preformat.ex:113` (Port + deadline + KILL) and the vendored MuonTrap.
13. ✅ **Postgres connection leak in hosting**: `data_store/connection.ex:106-140` creates a process with an unlinked `spawn` and keeps it in the process dictionary. If the caller dies before `close/1`, the owner and the DB backend stay forever. There is also a fixed `sleep 250ms` on every connect. The kernel already has the right `with_conn` (`platform_release_database.ex:247`). Minimal fix: the owner monitors the caller and closes on `:DOWN`.
14. ✅ **Sandboxes lost when the gateway fails**: `release_on_loss.ex:15` in `after_transaction` runs `{:ok, _job} = RestartSandbox.restart(...)` in a loop. If one insert fails, the remaining sandboxes are left with no placement and no restart. Fix: release and the inserts in `after_action`, in the same transaction.
15. ~~**Stripe webhook race**~~ *Withdrawn on review:* `register_payment_webhook.ex:12` leaves out `:executing` on purpose. A trigger during a run must enqueue a fresh run ("bring up to date"), otherwise a key change made during a run is lost.
16. ✅ **Flow job deduplication is effectively off**: `engine/flow/runner.ex:87` writes `"generation" => Ash.UUID.generate()`, and the uniqueness includes generation. `{:action,…}` steps perform their side effect before the stage row exists (inferred). *Deferred: `run-a-flow-through-one-deep-interface` will rewrite this code.*
17. **Retry of a non-idempotent command** in `hosting/interface.ex:520-545`: after a "repair" the same command (`ecto.migrate`) runs again.
18. **Non-atomic state writes**: `loop/hosts.ex:121` (read-modify-write without a lock). A fixed `.tmp` in `verdict_react.ex:302`, `observability/agent.ex:381`, `warm.ex:228`. `System.pid()` as a temp-file suffix is the same for all writers in one VM.
19. **Five pid-lock implementations** with different staleness rules. Only two check the process start time; the others rely on `kill -0`, so a reused pid holds someone else's lock. `Gc.alive?` and `Watch.alive?` disagree.
20. **Git without `GIT_TERMINAL_PROMPT=0`/`BatchMode`** almost everywhere (3 of 20 network call sites): push/fetch in an autonomous run can hang on a prompt. The loop's ssh has no `ServerAliveInterval`.

### 1.4 Security and isolation
21. ~~**CSP is report-only by default**~~ *Withdrawn: report-only by default is intended (SCR-002, decision D7 in `send-a-content-security-policy-from-the-shell`).* What remains is duplication: there are two policies (`web_kit/csp.ex`, `plugs/content_security_policy.ex`) plus admin's own.
22. **Storage key segments do not require a UUID** (`storage/objects.ex:940`, `filesystem.ex:325`, copies of each other). A tenant named `"exports"` or `"platform"` collides with system prefixes, and `delete_prefix("exports")` would wipe everyone's exports. A run named `"workspaces"` points at the parent of all workspaces. UUIDs are passed today (inferred), but there is no protection.
23. **The RLS tenant is put into the process dictionary in `change/3`, not in `before_action`** (`resource/changes/set_tenant_setting.ex:13` and its copy in kernel `set_row_tenant.ex`). Two changesets of one resource built before execution will overwrite the tenant (plausible, not reproduced).
24. ~~`Signature.key/1` and `binary_to_term` without `:safe`~~ *Withdrawn on review:* endpoint secrets are generated by the platform itself (`Signature.generate/0`), and `verify/4` is used only in tests. `:safe` in the gatehouse caches would break reading a cache that holds new atoms, and the caches are local and written by gatehouse itself.
25. The kits' JS hooks import files the kit does not ship: `@/js/passkey/get.js`, `@/js/core/flash_timeout.js`, `@/js/studio/draft/draft_hook.js`. This is a hidden contract with the product.

Checked and fine: there is one SSRF guard (`Lagrange.Http.Destination`) and it is done well (redirects, v4-mapped, NAT64, ports, body limit); Stripe HMAC + `secure_compare`; idempotent grants; money in integer minor units; `raw/1` in admin is safe; no `String.to_atom` on external input.

---

## 2. Duplication and overlaps (cross-cutting themes)

| # | What | Where | Proposal | ~lines |
|---|---|---|---|---|
| D1 | **Git shelling** | ~62 `defp git` in gatehouse (30), gatehouse_openspec (19), ops (6), loop, gen, engine, storage; 15 copies of `--git-common-dir`; 7 parsers of `worktree list --porcelain`; 2 copies of snapshot-tree (`loop/worktree.ex:270` ≈ `gates.ex:1500`) | Move `Lagrange.Loop.Git` down as `Gatehouse.Git`: `run/3 → {:ok,out}\|{:error,out}`, `Executable`, timeout and prompt-off env by default, `lines/2`, memoized `common_dir/1`, `worktrees/1`, `snapshot_tree/1` | 400–500 |
| D2 | **Landing ×4** | `loop/land.ex` (a copy of `Land.Steps` without the "merge tree == graded tree" check), `Gatehouse.OpenSpec.Land`, `ops/land.ex`, `ops/land_batch.ex` (`rehearse/rev/merge/git` copied) | One `Land.Steps`, the others become adapters | 170+ |
| D3 | **Small OS primitives** | 5 pid-locks, 9 "process alive" checks, 17 atomic writes, 6 shell-quotes for ssh, 3 ssh-option sets | `Gatehouse.PidLock` (pid+lstart), `Gatehouse.AtomicFile.write!`, `Gatehouse.Ssh`, one `Cmd.run(argv, timeout:)` on top of MuonTrap | 200 |
| D4 | **HTTP core ×2, Stripe client ×2** | `payments/http.ex` ≈ `kernel/http.ex` (same `@cap`, `bounded/3`); `billing/providers/stripe/request.ex` is a second Stripe client with a different error shape | Put the bounded-request core in `lagrange_resource`; billing calls `LagrangePayments.Stripe` | 110–150 |
| D5 | **Capacity wait ×4** | `publish/phases.ex:383` (sleep up to 30 min inside a job!), `:487`, `placements.ex:716`, `workers/await_capacity.ex` (the only one that snoozes) | `{:snooze, …}` everywhere | 150 |
| D6 | **Two stage runtimes in engine** | `flow/runner.ex` repeats `StageWorker.ensure_running/fetch/fail/start`; different `fail_run` policy (`{:ok,_} =` versus `_ =`) | A shared `Run.Admission` | 150–250 |
| D7 | **Two plan renderers in gen (already diverged)** | `gen.plan` through argv tasks and `Plan.render` through `Resources`: different `:for_visitor` semantics, two repo modules; two interpreters of the edit format | Igniter tasks as thin writers over `Plan.render` | 600–1000 |
| D8 | **Customer/operator authentication** | `accounts/{token,passkey,passkey_challenge}.ex` ≈ `operators/*` (differences are mostly names), 2 expiry workers; passkey assertion verified twice (`operators.ex:167` vs `verify_passkey.ex:76`) with different reactions to a counter regression; 2 copies of `PasskeysLive`, the `.PasskeyCreate` hook ×3 | A `Spark.Dsl.Fragment` per resource kind, one `Passkeys.assert/…`, one passkeys component in web_kit with a backend module | 500–700 |
| D9 | **Config and time ×3** | `Lagrange.Config` / `LagrangeApp.Config` / `LagrangePayments.Config`; `Engine.Clock` / `LagrangeApp.Clock` / `LagrangePayments.Clock`, while kernel (45), hosting (51) and billing (15) call `DateTime.utc_now()` directly, so the test kit's frozen time does not reach them | `Lagrange.Clock` in resource next to `Lagrange.Config` | few lines, a correctness gain |
| D10 | **Two extension registries** | `Lagrange.Extension` callbacks and app-env `gathered/1` (`:ash_domains`, `:tenant_lifecycle`, …) with two "is registered" filters; "call the optional callback if exported" is written 3× in kernel and ~41× as `function_exported?` in engine | One registry — the extension callbacks; a `use` behaviour with defaults instead of `Pipelines.call(seam, :atom, …)` | 220–270 |
| D11 | **Metering ×4** | raw Ecto over the string table `"consumption_records"` (`metering.ex:75,127`), `Ash.sum`, `Ash.aggregate`, `PeriodSums`; three computations of "spent in the period" (PeriodStanding, overage, gateway) | One query module; `project_tokens` through `PeriodSums` | 100 |
| D12 | **Small stuff** | inline sha256-hex ~10× although `Lagrange.Checksum.sha256` exists (and a duplicate `Engine.Digest.bytes`); 7 `slug/1`, 6 `seconds/1`, 3 duration; Decimal coercion 5× with different nil policy; fetch-or-tag ×9 in engine; SSE parser ×2 (`lagrange_ai` vs `anthropic.ex`); HTML-link scraper ×2 and redirect-loop ×3 in hosting; segment validator ×2 in storage | Reuse the existing helpers | 200 |
| D13 | **Test support** | 4 polling helpers (`Within.until`, 3 `eventually.ex`), 2 TestPolicy (browser/site), 3 tenant-isolation kits, 116 inline shell stubs in host tests (`lagrange-as` in 17 files) | Everything into `lagrange_test_kit`; a shared stub-map in `LoopHostCase` | 800+ (tests) |
| D14 | **Admin UI** | 25 `Layouts.admin` calls with 7 identical attributes; hand-built forms although `ash_phoenix` is present; 2 keyset paginations; 3 idle-session mechanisms; error translation copied 5×, and `Shell.UI` does not use gettext at all | Attribute defaults / `<.admin_page>`; `AshPhoenix.Form`; one `Pager` on Ash `page:` + streams; one timer + PubSub revocation | 500–700 |

---

## 3. Brittle abstractions

- **String and atom dispatch.** `Pipelines.call(seam, :fun, args, default)`: 29 places, and a typo silently returns the default. 41 `function_exported?` probes. The payment kind is encoded in key prefixes (`sub-`, `paynow-`, `credit-`, `refund-`, `convert-`), and `renew.ex` filters with `string_starts_with`. Provider capabilities are found through `function_exported?`/`module_info`. The model provider id lives in 4 registries (`Tier` does not know `:openai_compatible`). `resume_refused?` checks `inspect(reason) =~ "No conversation found"`.
- **Bypassing the layer check.** The kernel upgrader carries renames of upper layers (303 lines of `Lagrange.Engine.*`/`LagrangeWeb.Shell.*`) and writes `Module.concat(["Lagrange.Engine"])` so that the layer check does not see them. The steps should move to `lagrange_engine.upgrade`/`lagrange_web_kit.upgrade`.
- **Textual code edits.** gen inserts routes after the literal `"    pipe_through :browser\n"`, injects `:if={Roles.allowed?…}` into freshly generated HEEx with regexes, and removes seed blocks with regexes. Elixir declarations are parsed with an indentation regex (`scenario_links.ex`, 5 more `defmodule` extractors), although `Graph.References` already works through the AST.
- **Shell as a string.** `materialized_app.ex:351` builds an Elixir launcher as a heredoc, joins strings with `"; "` and hides it in `sh -c '…'`. `LagrangeApp.Serve.main/0` is better.
- **Process dictionary as a transport.** 17 `Process.put/get` in `lagrange.loop`. The `remote_seats` caches in `heavy_run/queue.ex` ignore their arguments. A global `Application.put_env` for `prompt_override` in replay creates a race between parallel runs. Hosting does `put_env(:ex_sandbox, …)` at load time.
- **Test hooks on production paths.** `Recording.take_failure` runs on every put. "Public so tests" appears 22× in hosting. 6 re-exports for tests in `DeploymentWorker`.
- **Forwarding ports.** `Port.Workspace` has 41 callbacks (git, project, network, sandbox, holder in one). ~120 hand-written `Binding.call` forwarders. A three-step delegate chain in hosting: `PlatformPort` → `Lagrange.Hosting` (30 `defdelegate`) → `Interface` → `Reconcile/Lifecycle`.
- **Return shapes.** `Events.transact` returns `{:ok, {:ok, x}}`, and ~12 callers unwrap it by hand. `git/2` has 6 shapes. `{:error, atom}` / string / tuple / Splode struct are mixed at package boundaries; `Attach.Refused` is the only `Refused` not on Splode.

---

## 4. Performance

1. **Engine StageWorker**: `existing_stage` ✅ reads all stages of a run and filters in Elixir up to 3× per job, although the `one_attempt_per_role` identity allows a direct `get_by`. `queued?/2` filters `oban_jobs` by `args->>'run_id'`, while `args @>` could use GIN.
2. **Hot reads**: tiers and plan cap are read on every profile resolution (versioned, with a correlated `not exists`), although they rarely change; a persistent_term with invalidation on `:publish` is needed. `PeriodStanding.of` (~6 queries) runs 4× per run (`engine/budget.ex`). `project_tokens` scans a month on every AI gateway request.
3. **Observability**: the fold has no `SKIP LOCKED`, read-then-upsert goes row by row, and 60 minute rows are re-read per hour. `RollupReporter` writes one row at a time, groups funnel events in Elixir, does `:persistent_term.put` on every flush (global GC) and advances the cursor before the write (loses the count on error). It needs `bulk_create`, `GROUP BY` in SQL and `ON CONFLICT … count = count + EXCLUDED.count`.
4. **Publish holds a queue slot for up to 30 minutes** (`publish/phases.ex:383`, sleep inside a job), see D5.
5. **Unbounded queries**: `list_runs_with_expired_capture` has no limit and no swept mark, so it grows forever. Histories on 6 admin screens have no limit. `agent_matrix` builds columns × subjects in mount.
6. **Double mount**: ~11 LiveViews without `connected?`/`assign_async`; `agent_profile_live` runs `Atlas.build` twice. The operator session re-reads the token and operator on every event, plus two timers.
7. **Gatehouse**: `tree_hash` (index copy + `add -A` + `write-tree`) runs 3–4× per precommit. `Gates.changed/0` is not cached and is called on every scoped step and every `idle?`. `passed_earlier` spawns `git diff` for every ledger row. `Gatehouse.Config.read` does `Code.eval_file` on every call, and the loop calls `Config.load` in 21 places. Only 4 of 166 git calls go through `Executable`. `Land.turn` polls once a second with no deadline.
8. **Memory**: `browser/render/resources.ex:378` holds all resources (up to 300 MB) and only then applies the 40 MB limit; `Objects.get` buffers the whole body before checking its size.

---

## 5. Maintainability

- **Narrative against the project's own rule.** ~45k lines of doc and ~9.5k comments, 570 `⚠️`, 259 moduledocs longer than 20 lines. Worst are storage (doc-to-code ratio 0.54), site (0.43), hosting (0.39). Ash `description` repeats the neighbouring comments. This is the cheapest and largest lever for reduction: move the "why" into the OpenSpec change and keep one ⚠️ per block. The `check_comments` check should be tightened, not only cleaned by hand.
- **Giant modules.** `loop/runner.ex` (3582 lines, 236 functions), `lagrange.loop.ex` (57 subcommands, a string dispatcher, the command catalogue defined twice: in the moduledoc and in `Mcp.@tools`), `gates.ex` (scheduler + IO server + ledger + keys + reports), `tests/lanes.ex` (`run_lanes` at 304 lines, Agents are stopped outside `after`), `LagrangeApp.Probe` (161 defp), `agent_profile_live` (1021). It needs one command table from which help, MCP tools and switches are derived; `Gates` should be split into `Scheduler`/`Ledger`/`Report`.
- **Dead surface.** In engine 33 of 182 `define(` have no calls (9 of 9 spot-checked, but an AshOban/JSON:API/external product may use them). In gatehouse 14 functions have no calls, ~80 are called only from tests, ~29 can become `defp`. `Payments.charge/4` is dead, and renewals bypass its `recurring?` check. Also `Steps.bind/2`, `DeploymentWorker.switch_over/2`, `Platform.Config.jobs/0`, `Objects.template_key/3`, `Swimlanes`, unused `show/hide`/`list/1`/`tone_text`. The `live_optimistic` dependency in web_kit is used only in a comment. `lagrange_canvas` has no consumer in the repository.
- **Expired compat debt.** 14 upgrade steps for the commits 10-29…11-21 (~5k lines in kernel). `lagrange_platform` with `platform_fallback` on every read of the `:lagrange_kernel` env. Axonn shims in test_kit/web_kit/hosting (every DB secret is written twice; `secret_key_base` is tied to the string `"axonn secret_key_base"`). `lagrange.install` ("delete after 2026-12-31"), the AxonnKit 0.1→1.0 path. `:tenant_content_domains` is read although the upgrader deletes it.
- **mix.exs drift.** jason `~> 1.2` in 11 packages and `~> 1.4` in 5, ecto_sql 3.12/3.13, plug 1.15/1.16, and so on; dependency paths are written two ways. A shared helper is impossible because of hex publishing, so a gate step for constraint consistency is needed. Two JSON engines (stdlib `JSON` in tooling, `Jason` at runtime), mixed within gatehouse.
- **The rule "env only in Config" is not followed** in ~58 places. `package_surface` apparently does not catch them: extend the check, otherwise the rule stays `(unenforced)` in practice. Engine has `Config.of/1` with no calls from lib, and `Config.oban/0` is ignored in 8 places with a bare `Oban` (a host with `oban:` will see its queues quietly diverge).

---

## 6. What to add to the list of directions

To "duplicates / overlaps / holes / brittle abstractions / reduction / standardization / patterns / performance / maintainability" add:

1. **Money correctness as a separate axis**: provider binding of operations, billing period, currency exponents, Decimal without float. The most expensive bugs were found here.
2. **Gate honesty**: can a gate say "green" having checked nothing (`:noop`, the `{:ok,nil}` catch-all, diverging registries, a cache on incomplete inputs).
3. **OS process lifecycle**: timeouts, killing the process tree, linked owners, no sleep inside jobs.
4. **Job idempotency and uniqueness**: unique states, deterministic generation, `insert_all` in a transaction, retry only for idempotent commands.
5. **Testability seams** (Config/Clock/Executable): one point through which a test replaces the world. There are three seams now, and some code bypasses them.
6. **Compat code lifetime**: an expiry date on every shim and a gate that fails an expired one.
7. **Enforceability of rules**: every `(unenforced)` rule in CLAUDE.md that is broken dozens of times (env outside Config, narrative) is a candidate for a check.
8. **One error shape at package boundaries**: Splode `%Refused{reason}`.
9. **Cross-cutting state invariants**: `Run.terminal_states/live_states/ended?` instead of 9 inline lists; guards derived from the state_machine.

---

## 7. Proposed order (OpenSpec changes)

**Wave 0: bugs, each with a failing test. Drafts are written (`status: draft`):**
- `charge-and-refund-through-the-paying-provider`: `provider:` in confirm/refund/credit, Stripe `pi_` refund, AmeriaBank AMD-only. Marked `critical`, only a human approves it. Decimal instead of float is moved to Non-Goals as a separate measurement.
- `fail-a-gate-step-that-ran-nothing`: `Mix.Task.rerun`, `:noop` as a failure, `Base.ref` in risk/quarantine.
- `fix-two-runtime-gaps-found-on-1127`: ReleaseOnLoss in a transaction, the connection owner monitors the caller.
- `bound-a-silent-agent-cli-turn`: `loop: [silent_minutes:]` (30 by default) in `Agent.Cli.collect`.
- Already covered by active changes: `tasks.md` parsing (`read-every-task-line-through-one-parser`), provider lookup (`find-a-billing-provider-through-one-function`), flow deduplication (`run-a-flow-through-one-deep-interface`).
- Moved to wave 1: unique temp names (`AtomicFile`), `GIT_TERMINAL_PROMPT=0` (`Gatehouse.Git`), `:openspec_check` in preset_coverage (needs an answer from the owner).

**Wave 1: shared primitives at the bottom (the largest deduplication gain)**
- `Gatehouse.Git`, `Gatehouse.Cmd` (timeout + kill the tree), `AtomicFile`, `PidLock`, `Ssh`; then migrate ~60 copies
- `Lagrange.Clock` and bounded HTTP in resource; one Stripe client
- one `Land.Steps` (loop + ops on top of gatehouse_openspec)

**Wave 2: structural consolidation by package**
- engine: `Run.Admission`, `transact` with a flat return, identity read of a stage, `use Port` with generated forwarders, behaviour defaults instead of `Pipelines.call`, shared changes in lifecycle
- kernel: Dsl.Fragment for auth resources, one `Passkeys.assert`, one extension registry, move the upgrade steps of upper layers
- gen: Igniter tasks on top of `Plan.render`, Igniter router helpers instead of splices
- admin/web: shared passkeys component, `AshPhoenix.Form`, `Pager`, `<.admin_page>`, `assign_async`
- hosting: snooze instead of sleep, one `SandboxHttp`, remove the three-step delegates

**Wave 3: volume and performance**
- narrative cleanup (≈12–18k lines) with a tighter `check_comments`
- close the compat windows: `expire-compat-packages-in-one-change`, floor-pin the upgrade steps, Axonn shims
- observability SQL rollup; cache for tiers and plan cap; `PeriodStanding` once per run; cache `tree_hash`/`changed` in gatehouse
- split `loop/runner.ex`, `lagrange.loop.ex`, `gates.ex`

---

## 8. Not checked, and risks

- Tests and gates were not run; the money effects 1.1.3–1.1.4 and the races (fold, RLS, flow jobs, gateway cap) are inferred from the code.
- Tenant isolation behind ~545 `authorize?: false` calls (engine 249, hosting 296) relies on RLS and was not audited.
- "Dead" public functions may be called by an external product (Axonn) through hex: check the consumers before deleting.
- Not read in depth: `beam/placements.ex`, `provision.ex`, `heavy_run/*`, `package_surface.ex`, `interaction.ex`, `hook.js` from live_optimistic, Ansible/shell in `lagrange_host/priv`.
