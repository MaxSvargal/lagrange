## Context

See proposal.md, Why. The gateway is ex_sandbox's `ExSandbox.Gateway`. It runs on the host as `ex-sandbox-gateway.service`, whose unit `lagrange_hosting`'s `sandbox_confinement` role installs. inet_drv marks a socket adopted with `{:fd, fd}` as prebound, and its close skips the real `close(2)`. Every forward therefore kept its descriptor.

On 2026-11-03 the gateway reached 1023 of 1024 descriptors at 05:41 UTC and refused every forward until about 05:56. The journal holds 9,747 `emfile` errors for that window. No alert fired, because the probe has no gateway health item. The leak ran at about one descriptor a minute for days and at about six a minute before the outage.

ex_sandbox 85ac91c added a NIF `netns_close/1`, `NetnsSocket.close/1` and `release/1`, and an `AcceptBackoff` on `:emfile` in the accept loop. Lagrange took it at 12c6dfb6. The same commit range set `LimitNOFILE=65536` on the gateway unit. The host received that limit by hand ahead of the converge.

ex_sandbox 827dbad, on its `sandbox-gateway` branch, closes the rest of the gateway's side. A keeper process owns each adopted descriptor from the moment it opens and closes it when the socket's port goes down, by any route. `NetnsSocket.close/1` and `release/1` are gone. The egress resolver's receive loop backs off through `AcceptBackoff`. Lagrange does not pin 827dbad yet.

The gaps, each with its owner and its state.

| Gap | Requirement | Owner | In flight |
|---|---|---|---|
| A killed forward leaks its adopted descriptor | `deployment/FR-214` S2 | ex_sandbox | done in ex_sandbox 827dbad; the Lagrange pin bump is pending |
| The egress resolver has no backoff at `:emfile` | `deployment/FR-214` S4 | ex_sandbox | done in ex_sandbox 827dbad; the Lagrange pin bump is pending |
| No headroom check or alert | `deployment/FR-213`, in its own change `watch-the-gateways-descriptors` | `lagrange_host`, `lagrange_hosting` | Lagrange `lane/gw-headroom` |
| Products restate platform dependencies | `platform/FR-105`; the wider encapsulation is `encapsulate-the-sandbox-libraries` | Lagrange tooling, then each product | Lagrange `lane/upgrade-shared-pins` and `lane/encapsulate-sandbox`; Axonn and Reelsberry `lane/no-platform-pins` |
| Gateway host ruleset drops loopback FINs | `deployment/FR-215` S2 | `lagrange_hosting` | no |
| Release slots run at a soft limit of 1024 | `deployment/FR-216` | `lagrange_host` | no |
| Stale epmd names from before the firewall fix | `deployment/FR-217` | `lagrange_host` | no |
| Isolation suite baseline unproven | none, task 7.1 | ex_sandbox | no |
| Leak rate rose from one to six a minute | none, task 7.2 | ex_sandbox and Axonn | no |
| `sandbox-gateway` not merged to ex_sandbox `main` | none, task 7.3 | ex_sandbox | no |
| The fix is not yet on the host | `deployment/FR-214` S5, tasks 8 | release step | waits for the soak |

`deployment/FR-214` S1 and S3 hold the behaviour 85ac91c already ships. They are in the requirement so that it states the whole rule. This change does not specify `deployment/FR-213`. The change `watch-the-gateways-descriptors` on `lane/gw-headroom` states it, and this change's release steps read the alert it adds.

## Goals / Non-Goals

**Goals:**
- Each gap is closed by a named owner, and the Lagrange side of each is graded by a test the contract names.
- The release that carries the fixes is verified on the host by a reading, not by the absence of an outage.

**Non-Goals:**
- Counting the release slots' descriptors. `deployment/FR-216` raises their limit, and a slot nearing it shows in its own errors first. A product that wants the count names the unit through an extension.
- Grading ex_sandbox's behaviour from Lagrange's suite. ex_sandbox's suite grades `deployment/FR-214` S1 to S4, and the pin bump carries the result.

## Decisions

### D1. The baseline, the leak rate and the branch merge are tasks with recorded answers

The isolation suite baseline, the leak rate and the branch merge each end in an answer. None changes what the platform does. A requirement for them would be one invented to hold a task. Each task names where its answer is written, and the change does not archive until the answer is there.

Alternative: a `testing` requirement that every isolation failure names its cause. Rejected for this change, because the 45 failures may all be the host, and then the rule would grade the harness rather than the gateway.

### D2. The gateway host keeps its own ruleset file and gains an order test

The gateway host's surface differs from a product host's. It has no web ports and no epmd or dist port guards. Rendering it from the firewall role's template would add switches for one caller. The file keeps its own content. `iif lo accept` moves above the conntrack rules, as 3472f3b0 did for the product ruleset.

Enforcement: a test in `lagrange_hosting` reads `roles/gateway/files/nftables.conf` and asserts the first rules of the input chain, as `firewall_rule_order_test.exs` does for the product ruleset. That test moves its key from `deployment/FR-071` to `deployment/FR-215` S1.

Alternative: one test in `lagrange_host` that reads every ruleset in the package tree. Rejected, because `lagrange_host` does not read `lagrange_hosting`'s files.

### D3. The release slot unit takes the gateway's limit

`product@.service.j2` sets `LimitNOFILE=65536`, the value the gateway unit carries. One value for both keeps one number to reason about. A slot holds each person's socket, each pooled database connection and each port to a sandbox, and 1024 is close for one busy node.

Enforcement: a render test over `product@.service.j2`. S2 is read on a converged host, and the cohost Molecule verify gains that read.

### D4. A converge removes stale epmd names by killing their sockets

A name that epmd holds after its node exited lives on an ESTABLISHED loopback socket whose FIN was dropped before 3472f3b0. The platform role reads `epmd -names` and the listening dist ports of the slots that run. For each name whose port has no listener, it runs `ss -K` on the connection from that name's registration to the epmd port. A live node's connection is never touched.

Alternative: restart `<product>-epmd.service` on each converge. Rejected, because OTP does not register a running node again when epmd restarts, so the restart would drop the live slots' names. During a deploy's overlap that breaks `deployment/FR-071`.

Alternative: clear names by hand once. Rejected, because every host that ran before 3472f3b0 may carry such names, and the role is where host state is declared (`deployment/FR-033`).

Enforcement: the task reports `changed` only when it removed a name, so a check run shows the pending removal.

### D5. The platform owns its dependency declarations, and the gate and the upgrade read the same rule

The user decided that a product does not manage Lagrange's dependencies. The platform owns the ex_sandbox, ash_sandbox and muontrap pins and overrides. The user also decided that the platform fully encapsulates ex_sandbox and ash_sandbox. Products call Lagrange's API only, their tests leave the platform and its libraries alone, and the sandbox probe is the platform's. That rule is the change `encapsulate-the-sandbox-libraries`, and this decision covers only the dependency declarations. One function in `lagrange_kernel` reads the product's `mix.exs` files and the `mix.exs` of each Lagrange package the product resolves, and returns each product declaration `platform/FR-105` forbids. Two callers use it.

- The product gate runs it as a step in the product's `precommit`. The upgrader adds the step to the product's `.gatehouse.exs` at the next pin.
- `mix lagrange.upgrade` runs it against the packages at the new ref before it moves the pin or fetches dependencies. It reports each finding and exits non-zero.

Alternative: the upgrade deletes the restated lines itself, as the `services.env` upgrader drops lines equal to the framework's (`deployment/FR-053`). Kept as a follow-up. The products remove their lines on `lane/no-platform-pins`, and an automatic removal would change which ex_sandbox a product runs without its author reading the diff.

Alternative: let the product keep its override and teach the upgrade to rewrite the ref. Rejected, because that keeps two places that decide one dependency, which is the defect.

Enforcement: the gate step, and the upgrade's exit status.

### Reuse record

- `Lagrange.Product.Wiring.findings/1`, the product's checkout and layout findings (`platform/FR-079`). Adopted as the model for D5's finding shape, `{path, line, message}`. Not extended, because it reads source text, and D5 reads dependency declarations from evaluated `mix.exs` projects.
- `Mix.Project.in_project/4` and `Mix.Project.config/0`. Adopted for D5, to read each package's `deps` without parsing `mix.exs` as text.
- Gatehouse's `deps.unlock` step. Not adopted, because it reports unused lock entries and knows nothing of who declared a dependency.
- `Lagrange.Product.Upgrade` and its step list. Adopted as the place D5's preflight runs, ahead of the pin move.
- `firewall_rule_order_test.exs`. Adopted as the shape of D2's gateway test.
- The `platform` role's existing epmd listener check in `release_env.yml`. Adopted for D4, which reads the same `ss` output and adds the name to port join.
- ex_sandbox's `AcceptBackoff`. Adopted by 827dbad for `deployment/FR-214` S4, so the resolver backs off by the same schedule as the accept loop.
- `deployment/FR-213`'s reader and alert from `watch-the-gateways-descriptors`. Adopted for task 8.3, which reads the gateway's count from them instead of adding a reader of its own.

## Risks / Trade-offs

- [The leak rate rise has an unknown cause, and a second leak may remain] → `deployment/FR-214` S5 reads the host for an hour after the restart, and `deployment/FR-213`'s alert warns at half the limit once its change lands.
- [`ss -K` needs a kernel built with `CONFIG_INET_DIAG_DESTROY`] → the task checks for it, and on a kernel without it reports the stale names without killing anything.
- [The gate fails Axonn and Reelsberry until their `lane/no-platform-pins` branches land] → the gate step ships in the pin that follows those branches, and the upgrade preflight names the lines to remove.
- [The 45 isolation failures are not all environmental] → task 7.1 records any that reproduce on Linux as ex_sandbox defects, and the release does not wait for them unless one touches descriptors.

## Migration Plan

1. Lagrange pins ex_sandbox 827dbad, and each product takes it with `mix lagrange.upgrade`.
2. `lane/upgrade-shared-pins` and the role changes of tasks 4 to 6 land in Lagrange. `lane/gw-headroom` lands with its own change.
3. Axonn and Reelsberry land `lane/no-platform-pins`, then bump their pin.
4. After the soak ends, no earlier than 2026-11-05 00:33 UTC, Axonn deploys. The product's `ops/host/deploy.sh --gateway` then restarts the gateway on the new release, as `deployment/FR-091` keeps that a separate step.
5. The operator reads the gateway's descriptor count each minute for an hour, and records the first and last readings under task 8.3.

Rollback: the previous release stays under `previous`. A gateway that fails its probe sandbox is not switched to (`deployment/FR-091` S5).
