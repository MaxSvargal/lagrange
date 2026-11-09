## Context

See proposal.md, Why. The facts this design rests on, read in Lagrange at ea550ce8 and Axonn at 13b01a9ef:

- `release.sh` `probe_sandbox` writes `degraded` to the deploy outcome when neither slot launches a sandbox, and switches anyway (`release.sh:389`). `deploy_end` copies it into `deploys.log` as the fifth column (`deploy-lock.sh:34`).
- `product-alert` `check_rows` raises `sandbox-launch` from the launch probe's state (`product-alert:358`) and `deploy-failed` from the deploy journal tag. Nothing in the alerting role reads `deploys.log`.
- Axonn's `--gateway` step disables a gateway that fails its probe, writes `degraded` and exits 0 (`deploy.sh:202` to `:208`). With a gateway that was not active before the switch, it prints that the platform's sandboxes move at the next deploy and exits (`deploy.sh:211` to `:213`). With an active one, it waits for the relaunch the restart causes and counts it (`deploy.sh:215` to `:222`).
- `Lagrange.Hosting.Extension` chooses at supervision start between the gateway client, whose `on_hello` runs `BootRecovery.run/0`, and a one-shot `BootRecovery.run/0` task (`extension.ex:148` to `:170`). `BootRecovery.serving/0` reads the running and starting records (`boot_recovery.ex:107`).

## Goals / Non-Goals

**Goals:** an operator hears of every `degraded` deploy without reading `deploys.log`; a switched gateway serves every running sandbox before the step ends.

**Non-Goals:** the wire, the cutover check and the gateway's order against the product, which `keep-the-gateway-and-product-compatible` decides; moving the gateway step into the platform, which `keep-one-copy-of-the-tooling` does.

## Decisions

### D1. The alert reads the deploy log's last row

`check_rows` gains one observation, `deploy.degraded`, true while the last row of `deploys.log` reads `degraded`. Its text names the row's sha and end time. Its next command is `journalctl -u ex-sandbox-gateway.service` when the row's sha starts with `gateway-`, and the probe units otherwise. A later row with any other outcome makes the observation false, which resolves it as every condition alert resolves today. Firing from the deploy scripts was rejected, because the scripts run under the deploy lock as the cutover account and the alert user owns delivery, and because a row is the one fact both sources already write.

### D2. Adoption is a release command the gateway step runs

`gateway.sh` gains `gateway_adopt`, which the gateway step calls after a passing probe where it now prints the next-deploy line. It runs one release command as the cutover account, `Lagrange.Hosting.Extension.adopt_gateway/1`, with the socket path. The command starts the gateway client under the hosting supervisor with the same `on_hello` the boot path gives it, then stops each running record whose sandbox the platform launched itself and queues an owed start for it through `ColdStartWorker`, one at a time. It returns `moved M of N` and the ids that have not moved within the relaunch window. The step writes `degraded` when M is below N, so D1 alerts. A host whose gateway was active before the switch keeps today's path, where the restart already relaunches every sandbox through the reconnecting client.

Restarting the release slot so it boots with the socket was rejected, because a slot restart is a platform deploy in all but name and drops every connection the release holds.

### D3. The call lives in the platform's gateway step

`encapsulate-the-sandbox-libraries` moves the gateway step into `lagrange_host` as `gateway-switch.sh` behind `mix host.gateway`, and deletes Axonn's `--gateway` branch. The call to `gateway_adopt` sits in `gateway-switch.sh`, so Axonn and Reelsberry take it through their Lagrange pin and neither tree changes.

### D4. Adoption follows the hosting decision point (amended 2026-11-05)

`adopt_gateway/1` (task 2.1) is the one part of this change in
`lagrange_hosting`. `split-the-core-from-the-agent-studio` D7 keeps the
package in Lagrange until 2027-02-05 or Reelsberry's sandbox decision,
whichever is first. If the decision moves the package into Axonn's
repository while task 2.1 is open, the task is re-filed there with
`deployment/FR-225/S1` and `S2`, and a person drops it here. The alert
(task 1.1) and `gateway_adopt` (task 2.2) are `lagrange_host` parts and
stay. The release command name the shell function calls is the boundary
between them, so it does not change with the move.

Decided 2026-11-05 (owner, 2026-11-05, on `split-the-core-from-the-agent-studio`
D7): "develop in Lagrange". This change proceeds as written. If the
decision point finds Reelsberry the only consumer, the package moves
whole into Reelsberry's repository, and an open task 2.1 is re-filed
there in place of Axonn's.

### Enforcement

FR-224 by the `deploy.degraded` observation in `product-alert`, tested in `test_product_alert.py` and keyed from `alerting_deploy_degraded_test.exs`. FR-225 by `adopt_gateway/1`, tested against a fake gateway mechanism, and by `gateway_adopt` in `gateway.sh`, tested with a stub release.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `product-alert` `check_rows` and `alerter.observe/6` | Reused for the new observation; no new delivery path. |
| `deploy-lock.sh` `deploys.log` | Reused as the alert's only input. |
| `Lagrange.Hosting.BootRecovery.on_hello/1` | Reused as the started client's `on_hello`. |
| `ColdStartWorker` owed starts (`queue_owed/1`) | Reused for the relaunch. |
| `gateway.sh` `gateway_id` | Kept beside the new function, sourced by the same callers. |
| `gateway_compatible` (`keep-the-gateway-and-product-compatible`) | Runs first and is unchanged; adoption starts only after it passed. |
| Axonn `running_sandboxes` and `RELAUNCH_WINDOW` | Reused by the step for the count and the window. |

## Risks / Trade-offs

- [Each moved sandbox restarts] → the same cost a gateway restart pays today, and the step moves one at a time.
- [The release command runs while requests arrive] → each record moves through the same owed start the request path uses, so a request during the move waits on the cold-start page rather than failing.

## Migration Plan

1. Land the alert. A host gains it at its next converge.
2. Land `adopt_gateway/1` and `gateway_adopt`, then the one-line call in `gateway-switch.sh`, in whichever of this change and `encapsulate-the-sandbox-libraries` merges second.
3. The next gateway switch on the shared host moves its sandboxes and reports the count.

## Open Questions

- Whether `adopt_gateway/1` should refuse while a deploy holds the lock, or rely on the step already holding it. The step holds it today, so the refusal would be dead code.
