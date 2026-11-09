## 1. The hand-back

- [ ] 1.1 Write `testing/FR-1175/S1` first in `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs`; red while `Gatehouse.Handback` re-points only links into the throwaway tree's `deps/`. Then re-point by design D1. Verify the file's tests. Fault-injection plan: re-point every link, not only dangling ones; S1 fails, since the path dependency's `priv/` then reads the lane's copy. Oracle: the old rule leaves the header link dangling and S1's check exits 1.

## 2. The background gate

- [ ] 2.1 Write `testing/FR-1175/S2` first in `packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs`, with the `mix` stub failing on a dangling link; red while `gate-worker.sh` re-points nothing. Then re-point by design D1 and D3. Verify the file's tests. Fault-injection plan: re-point only when the shadow is created; S2's second verdict is `failed`. Oracle: the first verdict without the fix names `_build/test/lib/x/include`.

## 3. The throwaway tree's deps

- [ ] 3.1 Write `testing/FR-1175/S3` first in `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs`; red while the hand-back only sets `MIX_DEPS_PATH`. Then link `deps` by design D4. Verify the file's tests. Fault-injection plan: drop the link; S3's check exits 1. Oracle: the check's `test -f deps/x/mix.exs` in the merged tree.

## 4. Two seedings at once

- [ ] 4.1 Write `testing/FR-934/S3` first in `ops/test/seed_builds_test.exs`; red while `Ops.Lanes` names a partial copy by the OS pid alone. Then name it by design D5. Verify the file's tests. Fault-injection plan: drop the unique number; S3 raises `File.Error` "file already exists" or leaves the package unseeded. Oracle: the error text the hand-back's `gettext` step printed.

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate resolve-a-cloned-builds-links --strict` and `mix gatehouse.handback`. Verify each exits 0. {no-behavior: gate runs; no logic}
