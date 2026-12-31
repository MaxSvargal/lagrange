# Tasks

- [ ] 1.1 The check gives a finding for an open task that plans a module of a family by hand (`verification/FR-12283/S1` to `S4`; `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_families.ex`). Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/task_families_test.exs` {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_families.ex -- the marker of a task is not read; a task the base holds counts as new
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_families_test.exs -- "the exit marker frees the task when it names the family and a reason"; "a ticked task, a module the base defines, in full or by its end, and a process change pass"
