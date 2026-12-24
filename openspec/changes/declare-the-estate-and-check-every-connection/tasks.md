## 1. The estate reader

- [x] 1.1 Write `deployment/FR-491/S1` to `S3` first in `packages/gatehouse/test/gatehouse/estate_test.exs` over estates in a temporary directory; S1 is red on the base, where no reader exists. Then add `Gatehouse.Estate.read/1` of design D2: `Code.string_to_quoted/2`, a literal-only walk, the key schema, derived mirror URLs and consumers, and refusals naming the file, the key path and the line. Verify S1 to S3. Oracle: a reader that calls `Code.eval_file/1` creates the marker of S3; a reader that ignores unknown keys passes `repos.shop.hots` in S2; a credential check that looks only at `public` misses a password in a host `address`. {tokens: 60000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/estate_test.exs`
  Fault-injection: packages/gatehouse/lib/gatehouse/estate.ex -- `known/5` ignoring unknown keys; the credential scan limited to `public`; the literal walk replaced by `Code.eval_file/1`
  Caught-by: packages/gatehouse/test/gatehouse/estate_test.exs:54 -- "a wrong key is refused by its path"; :76 -- "a password in a host address is refused too"; :87 -- "no code runs while reading"
- [x] 1.2 After 1.1, write `deployment/FR-492/S1` and `S2` first in the same file with a temporary `HOME`, `XDG_CONFIG_HOME`, `LAGRANGE_ESTATE` and a host-copy path injected through the application environment; S1 is red on the base. Then add `Gatehouse.Estate.locate/1` of design D4 and the matching of the current repository by remote URL, then directory name. Verify S1, S2. Oracle: matching by directory name first returns no repository for `TMP/shop-elixir` in S1; reading the pointer before the host copy returns B where S2 wants A. {tokens: 40000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/estate_test.exs`
  Fault-injection: packages/gatehouse/lib/gatehouse/estate.ex -- `current/4` matching the directory name before the remote URL; `source/0` reading the pointer before the host copy
  Caught-by: packages/gatehouse/test/gatehouse/estate_test.exs:123 -- "a pointer finds the estate and the checkout"; :142 -- "the order of the sources"

## 2. Generation on the host repository

- [x] 2.1 After 1.1, write `deployment/FR-459/S1` to `S3` first in `packages/lagrange_host/test/platform_generate_test.exs` over a temporary host repository; S1 is red on the base. Add `gatehouse` as a runtime dependency of `lagrange_host` (design D3). Then add the generation of `platform.yml` and the host entries of `hosts.yml` in `LagrangeHost.Platform`, call it from `LagrangeHost.Playbook.write/2` and `drift/2` when `ops/platform.exs` exists, merge generated and hand-written keys in `LagrangeHost.LoopRows` with the duplicate refusal of design D5, and add the `copy` task of `/etc/lagrange/platform.exs` to the `loop_host` role. Verify S1 to S3 and the existing playbook and loop-row tests. Oracle: a merge that lets the hand-written key win passes S1 and fails S2; generation with a timestamp in the header fails the second run of S1. {tokens: 80000}
  Verify: `cd packages/lagrange_host && mix test test/platform_generate_test.exs test/loop_checkout_test.exs test/loop_git_insteadof_test.exs test/loop_repo_env_test.exs test/host_plays_test.exs`

## 3. Show

- [x] 3.1 After 1.2, write `deployment/FR-460/S1` and `S2` first in `packages/lagrange_host/test/platform_show_test.exs`; S1 is red on the base. Then add `Mix.Tasks.Lagrange.Platform` with the `show` subcommand, its `--json` keys and the refusal of unknown flags. Verify S1, S2. Oracle: a `show` that prints the configured remote's URL instead of the derived mirror URL fails S1 on a checkout whose remote drifted. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/platform_show_test.exs`

## 4. Check

- [ ] 4.1 After 3.1, write `deployment/FR-461/S1` to `S3` and `deployment/FR-492/S3` first in `packages/lagrange_host/test/platform_check_test.exs` with a stub `ssh` on `PATH` that records its calls and prints a fixture host report; S1 is red on the base. Then add the `check` subcommand: rows through `LagrangeHost.Report`, the `next:` line, the summary, `--repo`, `--host`, `--json`, the exit code, and the host script of design D6 sent through the transport of `LagrangeHost.LoopProbe`. Verify S1 to S3 and FR-492/S3. Oracle: one SSH call per row fails the call count of S1; a `git fetch` in place of `git ls-remote` changes the refs S3 compares. {tokens: 70000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/platform_check_test.exs`
- [ ] 4.2 After 4.1, write `deployment/FR-462/S1` to `S5` first in `packages/lagrange_host/test/platform_check_workstation_test.exs` over bare repositories served by a stub `ssh` through `GIT_SSH_COMMAND`, and temporary consumer checkouts with `mix.exs` and `mix.lock` fixtures; S1 is red on the base. Then add the `remote:`, `upstream:`, `ahead:`, `pin:` and `consumer:` rows. Verify S1 to S5. Oracle: comparing remote URLs as strings without `ssh -G` reports an SSH alias as `fail`; reading the pin from `mix.exs` alone passes S4's `shop`; counting `ahead` against the remote-tracking ref instead of `ls-remote` misses a mirror that moved. {tokens: 80000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/platform_check_workstation_test.exs`
- [ ] 4.3 After 4.1, write `deployment/FR-463/S1` to `S4` and `deployment/FR-464/S1` to `S4` first in `packages/lagrange_host/test/platform_check_host_test.exs` over fixture host reports; S1 of each is red on the base. Then add the `host:`, `forward:`, `insteadof:`, `converge:`, `address:`, `seats:`, `steward:`, `staging:` and `stream:` rows and the host script's readings for them. Verify both sets. Oracle: an address scan that includes Markdown names `docs/host.md` in FR-463/S3; a steward row that counts any log line as a pass reports `shop` as `ok` in FR-464/S2. {tokens: 90000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/platform_check_host_test.exs`

## 5. Connect

- [ ] 5.1 After 4.2, write `deployment/FR-465/S1` to `S4` first in `packages/lagrange_host/test/platform_connect_test.exs` with the stub `ssh` of 4.2 and a temporary `HOME`; S1 is red on the base. Then add the `connect` subcommand of design D8 with `--repo`, `--estate` and `--dry-run`. Verify S1 to S4. Oracle: a connect that runs `git pull` moves `refs/heads/main` in S1; one that rewrites the whole pointer drops its other keys; one that stops at the first refusal leaves `kit` unconnected in S3. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/platform_connect_test.exs`

## 6. Loop hosts

- [ ] 6.1 After 1.2 and the tasks of `connect-the-orchestrator-to-its-loop-hosts` that add `Lagrange.Loop.Hosts`, write `coding-loop/FR-404/S5` first in `packages/lagrange_loop/test/lagrange/loop/hosts_test.exs`; it is red on the base. Then read the estate first in `Lagrange.Loop.Hosts`, name shadowed entries, and refuse `hosts add` and `hosts remove` for a declared repository. Verify S1 to S5. Oracle: a `hosts add` that writes and then warns leaves `hosts.json` changed in S5. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/hosts_test.exs`

## 7. Gates

- [ ] 7.1 Run `mix precommit`, `openspec validate declare-the-estate-and-check-every-connection --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`; oracle: each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
  Verify: the four commands exit 0
