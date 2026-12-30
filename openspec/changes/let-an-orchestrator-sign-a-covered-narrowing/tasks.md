## 1. The orchestrator's narrowing

- [x] 1.1 Let `--by orchestrator` sign a covered narrowing where the product sets `orchestrator_narrows:`, and leave to the person what the change, its contracts and its SCR mark {tier: deep}
  - Verify: verification/FR-1213/S4 verification/FR-1213/S5 verification/FR-1213/S6
  - Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex -- the reasons of `Narrowing.kept/4` dropped, and in a second run the absent setting ignored; packages/gatehouse_openspec/lib/gatehouse/open_spec/approve_replay.ex -- the narrowing replayed as a person's plain approval
  - Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_orchestrator_narrows_test.exs -- what the person kept is refused with its reason, and nothing is written; a rehearsal by any actor answers as the run by that signer would; with the setting the orchestrator signs a covered narrowing, and readonly passes it

## 2. A signed narrowing lands

- [x] 2.1 Replay a narrowing, staged or committed, as its signer's, and take several changes in one `--narrow` call, all or none {tier: deep}
  - Verify: verification/FR-1213/S7 verification/FR-1213/S8 verification/FR-9156/S5 verification/FR-9170/S4 verification/FR-9170/S5
  - Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve_replay.ex -- a person's narrowing replayed as a plain approval; in further runs the index not compared with the replay, and an agent or runner not excluded; packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex -- the refused call written all the same, and the signer not named to the commit's hooks
  - Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_orchestrator_narrows_test.exs -- the readonly step passes a person's committed narrowing, and not with one more line; stays refused over one more line, or a signer the product does not let; passes for its signer, and for no agent or runner; one refused narrowing refuses the whole call, and nothing is written; is named to the hooks of the narrowing's own commit alone
