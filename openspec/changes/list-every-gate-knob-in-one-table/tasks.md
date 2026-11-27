## 1. One table

- [x] 1.1 Write a test first in `packages/gatehouse/test/gatehouse/config_knobs_test.exs`: every `"GATEHOUSE_` string literal in `packages/gatehouse*/lib` that is read (not one gatehouse sets for a child) is a row of the knob table, and no file there calls `System.get_env/1` or `System.fetch_env/1` with a `GATEHOUSE_` name. It is red on the base, naming the 13 files. Then add the table and make `Gatehouse.Config.env/1` raise on a name it does not hold, and move the 13 reads onto it, each keeping its default and parsing. Verify the new test and the gatehouse and gatehouse_openspec suites. {tokens: 45000}
  Fault-injection: removed the GATEHOUSE_HEAP_CAP row from the table; the run went red with ArgumentError "GATEHOUSE_HEAP_CAP is not in the knob table" from capped.ex at test boot, before the case lists it; restored.
  Fault-injection (priv/mix scan): removed the GATEHOUSE_GATE_SLOTS row; the "every GATEHOUSE_ name" case failed with ["GATEHOUSE_GATE_SLOTS in gatehouse/priv/mix/gate_slot.exs"]; restored.
  Caught-by: `packages/gatehouse/test/gatehouse/config_knobs_test.exs`. (cases "every GATEHOUSE_ name the library reads is a row" and "no file reads past Gatehouse.Config.env/1"; red on the base before the move, 28 reads)
- [x] 1.2 Write a test first in `packages/gatehouse/test/mix/tasks/gatehouse_config_test.exs`: in a fixture project whose `.gatehouse.exs` sets `base:` and whose environment sets `GATEHOUSE_HEAP_CAP=100` and `GATEHOUSE_HEAPCAP=1`, `mix gatehouse.config` prints `base` from the file, `GATEHOUSE_HEAP_CAP 100` from the environment, `GATEHOUSE_DISK_FLOOR` at its default, and names `GATEHOUSE_HEAPCAP` as unknown with `GATEHOUSE_HEAP_CAP` as the nearest name; `--json` holds the same rows; the task exits 0. Then add the task. Verify the test. {tokens: 30000}
  Fault-injection: printed the default for a knob the environment sets; the case failed on the GATEHOUSE_HEAP_CAP line (unset, default) and the --json case on its row; restored.
  Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_config_test.exs`. (cases "prints the file's keys..." and "--json holds the same rows")
- [x] 1.3 Add one line to `docs/agents/gates.md` naming `mix gatehouse.config`, and rewrite `packages/gatehouse/api.snapshot` with `mix gatehouse.api --write gatehouse`. Verify `mix gatehouse.step doc_links`. {no-behavior: docs and snapshot} {tokens: 8000}

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit list-every-gate-knob-in-one-table --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
