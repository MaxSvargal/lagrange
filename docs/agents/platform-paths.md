# Platform paths

The acts below belong to a person. An agent runs the command only when the
person explicitly tells it to in the conversation, and then runs it in their
name with `GATEHOUSE_ACTOR` unset. Each command writes the commit or record
the gates read, so never write its trailers, a status or a tick by hand.
A refusal whose fix names a person names one of these commands. (check: packages/gatehouse/test/mix/tasks/gatehouse_instruct_test.exs)

| Act | Command | What the gates then accept |
|---|---|---|
| Approve drafts | `mix gatehouse.openspec.approve CHANGE... --commit` | the approved `contract.yaml` under `readonly` (`verification/FR-9128`) |
| Record a person's word on tests or read-only files | `mix gatehouse.instruct --covers GLOBS --words TEXT` | covered test rewrites under `test_integrity`, and staged read-only files under `readonly` (`verification/FR-9135`) |
| Raise a ceiling | `mix gatehouse.ceiling.raise NAME VALUE --reason TEXT` | the higher ceiling under `ceilings` and `readonly` (`verification/FR-1277`) |
| Narrow approved changes, all named or none | `mix gatehouse.openspec.approve CHANGE... --narrow --reapprove --commit` | the dropped scenarios an accepted SCR covers; where the product sets `openspec: [orchestrator_narrows:]`, the orchestrator runs it itself with `--by orchestrator` (`verification/FR-1213`) |

Acts any agent does without asking:

| Act | Command |
|---|---|
| Take a requirement id | `mix gatehouse.openspec.id_next CAPABILITY [--count N]`, or `--claim ID` for one already written |
| Open a lane | `mix gatehouse.lane.new NAME` |
| Land a reviewed lane | `mix gatehouse.land` |
| Check a change before approval | `mix gatehouse.openspec.approve CHANGE --check` |
