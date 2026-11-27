## Context

`Gatehouse.Tests.Closure` builds each test's closure from its references and adds `graph.globals` to every test; a changed file in
`globals` selects all tests (`closure.ex:441-447`), a changed local global selects the tests of its app. `tests: [globals:]` lists
files every test depends on, so a product puts config there when it cannot say which tests read it. Data read by a named test
only (`File.read!("config/x.tsv")`) then widens every selection.

## Decisions

- **D1. Reference, not declaration.** A file is read by a test when a string literal path or `Application.app_dir`/`File.read` call with that path appears in the test or its closure files; the scan already reads each source (`closure.ex:102`).
- **D2. A declared global stays global.** A product that lists a file in `globals` keeps the wide effect; the draft only changes files not listed.
- **D3. Unscannable means wide.** A path built at run time (`Path.join` over a variable) selects all tests that read files under that directory, never fewer than the scan found.
- **D4. The named-file route is a gate kind, not a flag.** `files:` takes a comma list, refuses a path outside the repository and a non-test file, and runs after the same prepare line as other gates.

## Evidence

- `~/lanes/rs11h-1127.md:7`, `:44-46`: 501 of 501 test files selected by a `lib/resher_web` edit; three whole-suite runs ended at the seat wall.
- `packages/gatehouse/lib/gatehouse/tests/closure.ex:91`, `:102`, `:259-275`, `:441-447`: globals joined to every closure and a changed global selecting `graph.tests`.
- `openspec/changes/key-tests-over-the-lock-rows-they-reach/proposal.md`: the same fix for `mix.lock` rows.
- Lane brief of gapdrafts-1127 (2026-11-27), item E: the data file and support module cases and the missing share figure.

## Risks / Trade-offs

- [A test reads a data file through a path the scan cannot see] -> D3 widens to the directory; the nightly whole proof (`land-on-affected-tests-and-prove-main-after`) finds any miss and the miss is repaired in the closure rules.
