## 1. Name the expected parks at launch

- [ ] 1.1 Before its first task, `mix lagrange.loop run` lists the open tasks whose definition of done needs a harness, recordings, a service or a person the host lacks, and starts the run (`coding-loop/FR-567`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/launch_expected_parks_test.exs` green, placing `coding-loop/FR-567/S1`.

## 2. Ask once

- [ ] 2.1 The questions of the tasks 1.1 names go to the owner together at launch; answers are written into the change's `tasks.md`, and a task with its answer is not parked for it (`coding-loop/FR-568`). {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/launch_answers_test.exs` green, placing `coding-loop/FR-568/S1`.
