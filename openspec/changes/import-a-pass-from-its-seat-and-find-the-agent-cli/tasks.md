## 1. The host names the checkout

- [ ] 1.1 Write `deployment/FR-385/S1` and `S2` first in `packages/lagrange_host/test/loop_host_prepush_test.exs` with the fake `systemctl` and seat files the file already uses; S1 is red on the base, where `--checkout` is an unknown argument and `--wait` prints no checkout. Then add `--checkout` and the last `--wait` line to `files/lagrange-prepush` by design D1, through `seat_clone` and `unit_seat`. Verify the test file. Oracle: a `--checkout` that always prints `$PREPUSH_CLONE` fails S1 on seat 2. {tokens: 25000} {tier: standard}

## 2. The import follows the seat

- [ ] 2.1 After 1.1, write `testing/FR-1285/S1` and `S2` first in `packages/gatehouse/test/gatehouse/pass_import_seat_test.exs` with a fake ssh runner; S1 is red on the base, where `--from-prepush` is refused. Then add `--from-prepush` to `mix gatehouse.passed.import` and the resolution of design D2 to `Gatehouse.PassImport`. Verify the new test and `pass_import_test.exs`. Oracle: an import that reads `<path>` of seat 1 fails S1 on the read path assertion. {tokens: 30000} {tier: standard}
- [ ] 2.2 After 2.1, write `testing/FR-1285/S3` first in `packages/gatehouse/test/gatehouse/handback_test.exs`; red while `Gatehouse.Handback.Host` imports from `host.path`. Then resolve the checkout there with the fallback of design D2. Verify `handback_test.exs`. Oracle: a handback that drops the fallback fails the existing `testing/FR-1211/S1` seam, whose host has no `--checkout`. {tokens: 25000} {tier: standard}

## 3. The rehearsal finds the CLI

- [x] 3.1 Write `coding-loop/FR-420/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/rehearsal_cli_path_test.exs` with a temporary `HOME`, a fake CLI and `PATH=/usr/bin:/bin`; S1 is red on the base, where only PATH is searched. Then add the lookup of design D3 to `Lagrange.Loop.Rehearsal`. Verify the new test and `rehearse_once_test.exs`. Oracle: a lookup that ignores `HOME` fails S1; a refusal that names only PATH fails S2. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/rehearsal_cli_path_test.exs test/lagrange/loop/cli_local_bin_test.exs test/lagrange/loop/rehearse_once_test.exs test/lagrange/loop/rehearse_preflight_test.exs` (25 passed). The test passes the home as `:home` and asserts the bare name is not on the PATH it runs with; turns and the sign-in check take the same lookup through `Lagrange.Loop.Agent.Cli.locate/2`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex -- `version/2` searched PATH only (the base)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rehearsal_cli_path_test.exs:37 -- "a CLI only in HOME's .local/bin gives the rehearsal its version"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex -- the refusal named only PATH (the base)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rehearsal_cli_path_test.exs:53 -- "no CLI on PATH nor in HOME's .local/bin refuses naming both"

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate import-a-pass-from-its-seat-and-find-the-agent-cli --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
