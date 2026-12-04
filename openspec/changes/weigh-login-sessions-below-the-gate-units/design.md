## Context

`slices.yml` writes the owner's user-manager slices (`deployment/FR-294`, `deployment/FR-349`, `testing/FR-1239`) under
the account's home. Nothing weighs the system-level `user-<uid>.slice` units that logind makes for each login. The
role already writes system units under a directory variable (`lagrange_serve_units`, `lagrange_steward_unit_dir`),
which a local-play test points at a temporary directory.

## Decisions

### D1. A drop-in per login account, none for system accounts

The role reads `lagrange_loop_session_passwd` (default `/etc/passwd`; a test points it at a fixture) and, for each
account with a uid from 1000 to 59999 (the regular-user range of systemd and Debian) other than the owner, writes
`user-<uid>.slice.d/50-lagrange-session.conf`:

```
[Slice]
CPUWeight={{ lagrange_loop_session_cpu_weight }}       # default 25
CPUQuota={{ lagrange_loop_session_cpus * 100 }}%        # default 4 cores
MemoryHigh={{ lagrange_loop_session_memory_high }}      # default 25%
```

System accounts keep systemd's defaults: on 217 `user-996.slice` (axonn-gw, lingering) holds the tenants' sandbox
gateways in `user@996.service/axonn.slice/axonn-sandbox.slice`, which the sandbox role bounds itself. The template
`user-.slice.d` is not used because it reaches those (SCR-001). A drop-in whose uid is no longer a login account is
removed: the role lists `user-*.slice.d/50-lagrange-session.conf` and removes those it would not write. A person
account made after a converge runs uncapped until the next one.

### D2. The owner's manager outweighs its own login sessions

`user@<owner uid>.service.d/50-lagrange-cpu.conf` sets `CPUWeight={{ lagrange_loop_manager_cpu_weight }}` (default
1000). The owner's session scopes keep weight 100, so inside the owner's slice the gates get ten shares to a login
session's one, and the owner's slice against a person's slice gets 100 to 25. Weights only act under contention: an
idle host still gives a session every core up to its quota.

### D3. Applied without a restart

After writing, the role runs `systemctl daemon-reload` and `systemctl set-property --runtime` is not needed: a
daemon-reload applies changed slice properties to running slices. The test checks the written files and the reload;
the host check reads `systemctl show -p CPUWeight,CPUQuotaPerSecUSec user-<uid>.slice`.

### D4. Bounds

`lagrange_loop_session_cpu_weight` and `lagrange_loop_manager_cpu_weight` are whole numbers from 1 to 10000 (systemd's
range), `lagrange_loop_session_cpus` a whole number over 0, `lagrange_loop_session_memory_high` a percentage from 1%
to 100%. An empty `lagrange_loop_session_cpu_weight` turns the feature off and removes every file it wrote.

## Risks

- A person's interactive work on 217 is slower under load. Accepted by the owner: work on 217 starts in the loops.
- `CPUQuota` caps a person's session even on an idle host; 4 cores is enough for an editor, a compile and one test.
