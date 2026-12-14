## ADDED Requirements

### Requirement: `deployment/FR-2236` - a loop host's mix run is placed by a tested Elixir router

`LagrangeHost.MixRoute.decide/1` SHALL take the facts of one mix run on a
loop host (the task and its arguments, the `LAGRANGE_MIX_*` settings,
whether the directory is in a git work tree, the latest answer of each
check host, two CPU readings, free disk of the temp directory and the work
tree, the fallback slot records and the cached builds of the repository)
and return one placement: `here_now`, `cached_vm`, `seat`,
`fallback_seat`, `warm`, `here_fallback`, `wait` or `refuse`, with the host,
class or slot it names and the line the shim says, by the rules of
`coding-loop/FR-1919`, `coding-loop/FR-2170`, `coding-loop/FR-2171`,
`deployment/FR-1676` and `deployment/FR-2040`. It SHALL do no I/O. The
loop_host role SHALL install the escript `lagrange-mix-route`, which reads
the facts as JSON on stdin and prints the placement as JSON, built from the
role's pinned `lagrange_host`. `lagrange-mix` SHALL gather the facts, ask
the router, execute the placement, and ask again with new answers each
poll; it SHALL hold no routing rule of its own beyond the commands that run
before any fact is read. With no router or a router that exits non-zero,
`lagrange-mix` SHALL exit 75 naming the router and the converge that
installs it, and run nothing.

#### Scenario: the router's table {#deployment/FR-2236/S1}
- **GIVEN** facts for a read-only loop subcommand with every slot taken, a VM with busy seats and a cached build, a light run with busy seats and a warm checkout, a heavy run with the CPU at 80% of a ceiling of 80, and a fallback with one slot expired
- **WHEN** `MixRoute.decide/1` runs on each
- **THEN** it returns `here_now`, `cached_vm`, `warm`, `wait` naming the ceiling, and `here_fallback` naming the reclaimed slot

#### Scenario: no read-only task waits for a slot {#deployment/FR-2236/S2}
- **GIVEN** generated facts whose task is `help` or a read-only `lagrange.loop` subcommand, with any slot, CPU and seat state
- **WHEN** `MixRoute.decide/1` runs
- **THEN** the placement is `here_now` or `cached_vm` and names no slot

#### Scenario: the shim's scenarios hold through the router {#deployment/FR-2236/S3}
- **GIVEN** the shim with the router installed beside it
- **WHEN** the scenarios of `packages/lagrange_host/test/loop_host_mix_test.exs` and `loop_host_mix_local_test.exs` run
- **THEN** each passes unchanged

#### Scenario: a missing router runs nothing {#deployment/FR-2236/S4}
- **GIVEN** a loop host checkout with no `lagrange-mix-route` on the shim's path
- **WHEN** `mix test` runs
- **THEN** the shim exits 75 naming `lagrange-mix-route` and the loop_host converge, and neither a seat nor the real mix ran
