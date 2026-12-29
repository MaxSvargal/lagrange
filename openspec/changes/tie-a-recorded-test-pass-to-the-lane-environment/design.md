## Context

See proposal.md, Why, for what the key holds today and where passes
live. The passes are shared by every checkout of the repository, so
one environment's pass reaches all the others. A key is built by
`node_keys/4` in the node mode and by `file_keys/3` in the module mode
and for a test that reads the whole tree.

## Decisions

### D1. The fingerprint is one global entry

`Closure.build/2` already adds `.gatehouse.exs tests:` to `globals`
and `hashes`. Add `.environment` the same way. Both key builders take
`graph.globals`, so one entry reaches every closure mode and neither
builder changes. No store layout change.

### D2. What the fingerprint holds

A sha256 over these lines:

- the OTP release and ERTS version (`:erlang.system_info(:otp_release)`,
  `:version`) and `System.version/0`;
- the OS family and architecture
  (`:os.type/0`, `:erlang.system_info(:system_architecture)`);
- the `sh` that PATH resolves to in the test's env: the real path of
  `System.find_executable("sh")` after symlinks, and its content hash.
  A symlink to `/bin/dash` and `/bin/dash` give the same line; bash
  and dash differ.

Not held: other variables, the user, the working directory, tool
versions beyond Elixir and OTP.

### D3. The env is the child's

Keys are planned by one process and recorded by another with a
different PATH (`dash_sh/0`). `keys_in/3` and `build/2` take
`env:`, a PATH-bearing keyword list defaulting to `System.get_env/0`.
`Affected.selection/3` takes the lane env, and a lane built by
`ops/lib/lanes.ex` passes the env it will run with. A plan that runs
tests in several envs keys each lane for its own env.

### D4. Alternatives not taken

- Store passes under an environment directory: the same effect with
  a layout change, and prune and import (`PassImport`) need updating.
- Run every lane under dash on a Mac: hides the bug, and a bash-only
  failure on the server stays possible.

## Risks

Every machine class re-records once. A Mac and the server have
different fingerprints for good, so a pass proven on the server no
longer excuses a Mac run, and `PassImport` of a gate pass is
unchanged because it copies gate records, not test passes.

## Answers

- The `sh` line holds the content hash of the resolved file.
- `bash` stays out of the fingerprint until a failure shows it is
  needed.
- When the planner cannot see the lane's env, it keys the lane with
  its own env and prints one line saying so.

## Cost

Landing makes every recorded pass a miss, so the whole suite runs
once. Each machine class (Mac, dash lane, server) then records its
own passes and pays that full run once more. The owner has accepted
this cost.
