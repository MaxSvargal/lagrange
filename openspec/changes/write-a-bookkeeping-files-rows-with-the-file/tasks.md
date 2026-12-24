## 1. The attribute line

- [ ] 1.1 Write `verification/FR-1415/S1` first in `packages/gatehouse/test/gatehouse/bookkeeping/write_test.exs` over a tmp git repository with a `.gatehouse.exs`, red on the base. Then add `mix gatehouse.bookkeeping --write` and the fix of the `bookkeeping.attributes` step (design D1, D3). Verify the file and `packages/gatehouse/test/gatehouse/bookkeeping_test.exs`. Fault-injection plan: append the line at the file's end in front of an unrelated later line; S1's position assertion fails. Second: write a line for every file on every run; the second run changes the file and S1 fails. Oracle: a command that writes nothing passes the second half and fails the first. {tokens: 30000} {tier: standard}

## 2. The ratchets entry

- [ ] 2.1 Write `verification/FR-1416/S1` and `S2` first in the same file, red on the base. Then add the entry (design D2). Verify the file and `packages/gatehouse/test/gatehouse/bookkeeping_debt_test.exs`. Fault-injection plan: write the owner of the git author; S1's owner differs. Second: write an entry when the trailer is missing; S2 fails. Oracle: an entry for every file passes S1 and fails S2. {tokens: 30000} {tier: standard}

## 3. Prompts and gates

- [ ] 3.1 Name `mix gatehouse.bookkeeping --write` in the lane protocol's bullet on new tracked files and in `docs/agents/gates.md`. {no-behavior: docs} {tokens: 4000} {tier: standard}
- [ ] 3.2 Run `openspec validate write-a-bookkeeping-files-rows-with-the-file --strict`, `mix openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000} {tier: standard}
