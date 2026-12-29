## 1. The pack (`coding-loop/FR-1872`, `coding-loop/FR-1873`)

- [x] 1.1 Write `coding-loop/FR-1872/S1` to `S3` and `coding-loop/FR-1873/S1`, `S2` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/pack_test.exs` over a fixture worktree (a change with `tasks.md`, a delta spec, a `contract.yaml` and three source files); red while `Lagrange.Loop.Pack` does not exist. Then add `Lagrange.Loop.Pack.build/3` in `packages/lagrange_loop/lib/lagrange/loop/pack.ex` by design D1 to D3. Fault-injection plan: print every module of a file whatever the task names; S1 fails on the unnamed module. Second: cut at the byte instead of the line; FR-1873/S1 fails on a half line. Oracle: a pack that prints whole files passes S1's spans and fails S4's size bound.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/pack_test.exs` green (run on 178). {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pack.ex -- every module of a file is printed whatever the task names
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pack_test.exs -- "the pack names the task's files, spans and scenario lines"

## 2. The join and the setting

- [x] 2.1 Write `coding-loop/FR-1872/S4` and `coding-loop/FR-1873/S3` first in `pack_test.exs`; red while `Prompt.first/1` ignores `ctx.pack` and `Config` has no `pack_bytes`. Then add `pack_bytes: 6000` to `packages/lagrange_loop/lib/lagrange/loop/config.ex`, join `ctx.pack` in `Prompt.first/1` and `Prompt.next/1` in `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`, and build it in `context/5` of `packages/lagrange_loop/lib/lagrange/loop/runner.ex` with the task's stall finding as the red and `text: ` set when `brief` is empty. Fault-injection plan: join the pack before the head; S4 fails on the order. Oracle: a join that appends the pack twice passes S3 and fails S4's once.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/pack_test.exs` green (run on 178). {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- `first/1` joins the pack before the head
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pack_test.exs -- "the prompts carry the pack once after the task body"
