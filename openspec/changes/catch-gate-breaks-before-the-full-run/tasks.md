## 1. Reference check

- [ ] 1.1 Write `verification/FR-1428/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/change_path_refs_test.exs` over tmp-dir fixtures, then add `Gatehouse.OpenSpec.ChangePathRefs`, its reason in `Gatehouse.OpenSpec.ArchiveReady`, its place in `Gatehouse.OpenSpec.checks/0` and the `change path ref` step of `Ops.Gates`. Oracle: a scan that reads every `openspec/changes/` string, fixtures included, fails the repository's own checks. {tokens: 40000}
  Verify: verification/FR-1428/S1, verification/FR-1428/S2: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/change_path_refs_test.exs test/gatehouse/open_spec/archive_ready_test.exs` green.

## 2. Test integrity

- [ ] 2.1 Write `verification/FR-1427/S1` to `S4` first in `packages/gatehouse/test/gatehouse/source_rules/test_integrity_test.exs`, then read moved test headers and deleted tests' scenario keys in `Gatehouse.SourceRules.TestIntegrity`. Oracle: a rule that accepts any deletion passes S3 and fails S4; a count over the whole diff alone passes S1 and fails the existing `verification/FR-1002/S10`. {tokens: 60000}
  Verify: verification/FR-1427/S1, verification/FR-1427/S2, verification/FR-1427/S3, verification/FR-1427/S4: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/source_rules/test_integrity_test.exs test/gatehouse/source_rules/test_integrity_person_test.exs test/gatehouse/source_rules/test_integrity_code_globs_test.exs` green.

## 3. Cancel

- [ ] 3.1 Write `deployment/FR-1499/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_hangup_test.exs`, then add `REPO cancel` to `lagrange-lane-gate` (usage line, header, entry trap). Oracle: a cancel that stops the unit before the entry ends the client without its cancelled line. {tokens: 40000}
  Verify: deployment/FR-1499/S1, deployment/FR-1499/S2: `bash -n` on the script and a scratch run of `cancel` with none and one held seat; the `local_play` test needs a host that has not converged the role. {no-behavior: the local_play test cannot run on a converged host}

## 4. Gates

- [ ] 4.1 Run `GATEHOUSE_ACTOR=agent mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate catch-gate-breaks-before-the-full-run --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
