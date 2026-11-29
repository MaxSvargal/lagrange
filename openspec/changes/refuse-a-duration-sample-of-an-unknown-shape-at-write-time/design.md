## Context

The store keeps up to `@samples` per row as a term file (`packages/gatehouse/lib/gatehouse/tests/store.ex:87`). Main's writer passes integers and tuples and anything else bare (line 93). A second writer on another lane wrote tuples a reader of main could not use.

## Decisions

- **D1. Same table as the reader.** The writer's known shapes are the reader's, so a sample the writer accepts is one the reader reads. storefix-1126 defines them; a shared function removes a second copy.
- **D2. `:skipped`, not a raise.** A recorder runs at the end of a gate; a crash there loses the verdict. The skip is counted and shown instead.
- **D3. Value, not envelope.** The `{:at_load, value, factor}` envelope is approved (`testing/FR-1361`); only an unknown value or factor is refused.

## Evidence

- `~/lanes/storefix-1126.md`: cause in the code; the fix writes `record_duration/4` to return `:skipped` for "a sample of no known shape" and reads every writer on main (Recorder, Lanes record_lane and record_peak, StartOverhead, SerialReport, Prediction.record) as passing integers.
- `~/lanes/storefix-1126.md` lines on the crash: `Store.test_durations/1`, "protocol Enumerable not implemented for Tuple", the mixed list `[{:at_load, 13748, 1.0}, 900]`.
- `packages/gatehouse/lib/gatehouse/tests/store.ex:93`: main keeps an unknown sample bare.

## Risks / Trade-offs

- [A new tier with a new shape] -> its writer adds the shape to the table with its test, as for the others.
