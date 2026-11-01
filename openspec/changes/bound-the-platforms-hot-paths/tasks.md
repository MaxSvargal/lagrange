## 1. Assets

- [ ] 1.1 Stream materialization through `Objects.stream_to/3` and skip present files; verify `assets/FR-024/S1` and `S2`

## 2. `:api` loop

- [ ] 2.1 Add cache breakpoints as D2 says; verify `model-access/FR-060/S1`
- [ ] 2.2 Retry before the first event and raise the receive timeout as D3 says; verify `model-access/FR-061/S1` and `S2`
- [ ] 2.3 Pass tool result content blocks through; verify `model-access/FR-062/S1`

## 3. Sweeps

- [ ] 3.1 Write the query-count test first and record the count at 1 and 51 tenants in `design.md`; verify it fails on `main`
- [ ] 3.2 Move the four triggers to global reads with partial indexes, and batch the reconcile worker's tenant read; verify `engine/FR-546/S1` and `mix ash.codegen --check`

## 4. Metering

- [ ] 4.1 Enqueue a call's units with `Oban.insert_all/2`; verify `metering/FR-039/S1` and `S2`

## 5. Gate

- [ ] 5.1 Update `api.snapshot` for any new public function and run `mix precommit`; verify it passes
