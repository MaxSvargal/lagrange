## Context

`Ops.Starter.check/2` ends with `boot!/2` (`ops/lib/starter.ex:62`), which starts a throwaway Postgres with `docker run
-d ... -p 127.0.0.1::5432`, waits for it, reads its port and boots the release against it
(`ops/lib/starter.ex:92` to `:131`). Every docker call is matched on `{_, 0}`. The lane-gate entry checks a step name's
characters before it builds the run (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:136`
to `:139`).

## Evidence

From the kitobjfix-1128 report, `/home/dev1/lanes/kitobjfix-1128.md`, and its copy of the train log,
`/home/dev1/lanes/kitobjfix-train98.log` (from `/home/dev2/orch/prepush-train98-1128.log`, lines 33 to 41 there):

1. `/home/dev1/lanes/kitobjfix-train98.log` line 35: `starter product: mix release --overwrite --quiet passed`.
2. Line 36: `docker: Error response from daemon: failed to set up container networking: driver failed programming
   external connectivity on endpoint dazzling_khorana (19aa74ee15a4...): error while calling RootlessKit
   PortManager.AddPort(): listen tcp4 127.0.0.1:32794: bind: address already in use`.
3. Lines 39 to 41: `no match of right hand side value:` and `{"1e6f560c1769f7b8fcc9c69accf16c7af4ac90abeeeab3fd8db56da0be62814b\n",
   125}`.
4. The report's verdict: environment on 178. kitobj touched only `packages/lagrange_test_kit` and two drafts; 46 of 47
   kept `packages_compile_alone.log` files on 178 seats 2 to 4 are empty (passing runs), and only this run holds a
   failure. The report names the three match sites (`ops/lib/starter.ex:93`, `:103`, `:112`) and the misleading hint
   (`ops/lib/gates.ex:581` in the report, the `fix:` line of the step, `ops/lib/gates.ex:582` on main `d76b8f0e9`).
5. The report's three tries of the step through the lane gate, all refused:
   `step:packages compile alone` split by ssh, exit 2 with the usage line; `'step:packages compile alone'` quoted, exit
   2, `step:packages compile alone names no step`; `step:packages_compile_alone` accepted by the wrapper (heavy run
   `1795827312927410-c08e`), then `gatehouse.step: no step "packages_compile_alone"`, exit 1
   (`/home/dev1/lanes/kitobjfix-step-a.log` lines 14 and 15).

## Decisions

### D1. A docker helper that raises by name (`platform/FR-342`)

`boot!/2` calls one `docker!/2` helper that runs `System.cmd("docker", args, stderr_to_stdout: true)` and on a non-zero
status raises `starter product: docker ARGS exited N` with the output. The step classes a raise that starts with
`starter product: docker` as environment, so the gate prints the environment line instead of the compiler hint.

### D2. Retry on a bind race, or a fixed-port pool (`platform/FR-343`)

Docker's own port choice comes from the kernel's ephemeral range, which the host's client sockets share, so a retry
almost always gets a free port. Up to three tries, removing the failed container each time. A check host that sees
the race often may set `LAGRANGE_STARTER_PG_PORTS=FROM-TO` outside the ephemeral range; the starter then binds the
first port of the pool it can, under the same three-try bound. Rejected: `--network host`, which collides with the
host's own Postgres on 5432.

### D3. A slug for a spaced step name (`deployment/FR-1615`)

The entry keeps its character check, so no shell word with spaces reaches the seat; `gatehouse.step` resolves a name
that matches no step by replacing `_` with a space and taking the one step it then names. Rejected: allowing spaces in
the entry, which needs quoting through ssh and breaks the run's unit and log names.

## Risks / Trade-offs

- A retry hides a host that is out of ports; the third failure still raises with all three outputs.
