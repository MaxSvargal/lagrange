## Context

`halt/2` prints the ceiling line `gatehouse: this VM holds T MB, over its ceiling of C MB (GATEHOUSE_VM_CEILING);
halting ...` and `largest/0` (`packages/gatehouse/lib/gatehouse/ceiling.ex:89`) sorts by `Process.info(pid, :memory)`.
`report_side_by_side/3` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:2433`) prints `FAILED (#{inspect(status)})`.

## Decisions

### D1. Held binary per process

`Process.info(pid, :binary)` lists `{id, size, refcount}` of each refc binary the process references. The report sums
`size` per process (a binary shared by several counts in each; the line says "references"), takes the top five and
prints `held binary: PID B MB LABEL; ...` and `top five reference S% of binary`. One pass over `Process.list/0`, at halt
time only, so the cost is paid once.

### D2. The lane line names the ceiling

When a lane exits with 137 and its log holds the ceiling line, `report_side_by_side/3` prints
`LANE FAILED (vm ceiling C MB, binary B MB), full log at LOG`, with C and B read from that line. The `(137)` form stays
for every other 137. A reader that matches `FAILED \(137\)` (the train queue bridge) then no longer reads a ceiling halt
as the host's.

### D3. The landing queue's class

The platform's landing queue (`mix lagrange.land` and the bridge that carries trains until it does) SHALL class
`FAILED (vm ceiling` as `real`. The requirement names the line, so the bridge's owner can match it without reading
gatehouse code.

## Risks

- A ceiling halt caused by another test's leftover processes is still the tree's: the tree's tests own their VM.
