## Why

The owner (2026-11-29, translated): "178 is idle while 130 builds everything. Can you fix this once and for all?" and "checks belong on the CI server, that is the rule and the law". On 2026-11-29 between 07:52Z and 08:12Z, 130.17.17.61 ran at load 80 on 16 cores while 178.172.172.255 (64 cores) sat idle. The beams sampled there spent 6.9 cores, and every one of them was a Mix compile or test, apart from the loop VMs and two releases (design, Evidence).

The earlier changes moved only the loop's gates. `run-loop-checks-on-a-check-host`, `route-each-loop-gate-to-the-seat-that-finishes-first` and `stop-the-route-fallbacks-a-ready-seat-does-not-need` route `mix gatehouse.run` (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:137`), and the unlanded `keep-every-check-off-the-agents-host` (lane lgroute178-1129) adds a knob for the same gates and the scoped-tests hook. Every other mix still runs where it is started:

- a turn's own commands, run through `sudo lagrange-as` (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:250`);
- the focused tests of a slot (`packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex:168`);
- the slot preparation's `deps.get`, `compile` and `gatehouse.githooks` (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:14`);
- the warm seed's `deps.compile` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:568`);
- the git pre-commit hook's `mix format` (`packages/gatehouse/priv/githooks/pre-commit:63`);
- the plugin's scoped-tests hook (`packages/gatehouse_openspec/priv/claude_plugin/scripts/scoped-tests.sh:40`) and its precommit steps (`packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh:82`);
- trains' and lanes' own `mix` commands.

Routing each caller one by one is how the earlier fixes missed the rest. All of them find `mix` on the PATH.

## What Changes

- One entry point: `lagrange-mix` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`) is `mix` first on every PATH of a loop host that has a check host. It sends the work tree to a lane-gate seat of the check host and runs the same command there in the seat's warm build. It streams the output, returns the exit status, and brings back only what the command changed (files, index, a commit), so format, deps.get, snapshot and committing tasks still work (`coding-loop/FR-1919`, `deployment/FR-1676`).
- The overflow, the owner's correction of 2026-11-29 (translated: "130 must carry no checks and no tests at all ... only when 178 is overloaded may anything run on 130, and even then without overloading 130"): only when every seat of 178 is busy, an unreachable 178 counting as busy, may a run go to 130, at nice 19 and only while 130's load average is below its cores, with `build:fallback:130`. Otherwise it waits for the first free seat on either host. No estimator, no setting.
- `lagrange-lane-gate REPO mix:SPEC` runs that command in a seat as a light gate, and `lagrange-mix-seat` beside it does the work inside the seat (`deployment/FR-1677`).
- The loop's own VM, `mix lagrange.loop`, is an exception. It runs on 130 on a build the seat compiled for its tree, kept in a cache by tree, so it does not compile on 130 either (`deployment/FR-1676`).
- An agent hook's task is the other exception: the plugin's PreToolUse `mix gatehouse.openspec.protected_paths` and SessionStart `mix gatehouse.githooks` run here on the loop VM's cached build, never on a seat, so a tool call never waits for a seat (`deployment/FR-1676/S7`; design, Evidence).
- The health pass raises `build:130` for any beam that compiles or tests on the loop host for over 2 minutes while a seat of 178 is free (read with the new read-only `lagrange-lane-gate REPO seats`, `deployment/FR-1677`), naming its directory, and `build:fallback:130` for a fallback (`coding-loop/FR-1920`).
- The rule a lane brief gives, "no mix build or test on 130", becomes enforced. No lane, train or turn needs a routing rule of its own.

## Supersedes and completes

- Completes `run-loop-checks-on-a-check-host`, `route-each-loop-gate-to-the-seat-that-finishes-first` and `stop-the-route-fallbacks-a-ready-seat-does-not-need`. Their gate routing stays. A gate they keep on 130 still runs on the check host, because its mix is this one.
- Supersedes the unlanded `keep-every-check-off-the-agents-host` (lane/lgroute178-1129). Its `checks: :gate_host` knob and the scoped-tests stand-down are not needed once every mix of the host goes to the check host.
- Supersedes the draft `seed-every-env-a-slot-compiles` (`coding-loop/FR-1902`, `coding-loop/FR-1903`). A slot whose every mix runs on the check host needs no warm seed and no `_build`. Removing the seed and the slot's compile is task 3, done once the host runs this mix.

## Non-Goals

- A release of the loop VM. The VM runs from the seat's build.
- Changing the gates' own routing, or Gatehouse's heavy queue on the check host.
- Mix commands outside a git work tree. They fall back with the alert.

## Impact

`lagrange_host`: the loop_host role (`tasks/nobuild.yml`, `templates/lagrange-mix.env.j2`, `files/lagrange-mix`, `files/lagrange-mix-seat`, `files/lagrange-lane-gate`, `files/lagrange-health-units`, defaults). `lagrange_loop`: `Lagrange.Loop.HealthPass.Units` (`units.ex`). No resource changes.

## Consumers

- Lagrange's and RESHER's loops on 130.17.17.61: every mix command of their turns, slots, hooks and gates runs on 178.172.172.255 (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`).
  Cost: each command first bundles the work tree and goes over ssh, about a second for a clean tree. 178 needs lane-gate seats for the loops' concurrency (16 per repository instead of 2).
  Escape hatch: remove `lagrange_loop_check_hosts`. The converge then installs no `lagrange-mix`; unlink `/usr/local/sbin/mix` and `~/.local/bin/mix` by hand.
- Lanes and trains run by dev2 on 130: their `mix` runs on 178 too (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/nobuild.yml`).
  Cost: the same.
  Escape hatch: call the toolchain's `/usr/local/bin/mix` by its path, which the health pass raises as `build:130`.
