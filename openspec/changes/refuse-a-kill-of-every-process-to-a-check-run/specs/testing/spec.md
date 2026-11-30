## ADDED Requirements

### Requirement: `testing/FR-1634` - the signal rule refuses a target read as text and sees a wrapped kill binary

The source rule `ops/test/gates/group_kill_test.exs` SHALL refuse an Elixir `System.cmd("kill", ...)` whose argument list holds `String.trim(`, unless its signal is `"-0"`, since the binary turns a negative target into `kill(-1)`. Its shell scan SHALL read a `kill` behind `env`, `setsid`, `nice`, `timeout` or `stdbuf` as the binary, with the same proof of a positive target that a bare `kill` needs.

#### Scenario: the dynamic forms are refused {#testing/FR-1634/S1}
- **GIVEN** `System.cmd("kill", ["-9", String.trim(pid)])`, and the shell lines `env kill -s KILL "$vpid"`, `setsid kill -9 "$pid"`, `nice -n 19 kill -TERM $x`, `timeout 5 kill -9 "$(cat f)"` and `stdbuf -oL kill -9 -1`
- **WHEN** the rule reads them
- **THEN** each is refused

#### Scenario: a checked target passes {#testing/FR-1634/S2}
- **GIVEN** `System.cmd("kill", ["-0", String.trim(pid)])`, `System.cmd("kill", ["-9", Integer.to_string(pid)])`, `env kill -s TERM 42` and `env kill -s KILL "$vpid"` after `[ "$vpid" -gt 0 ]`
- **WHEN** the rule reads them
- **THEN** none is refused, and the tree holds no refused call

### Requirement: `testing/FR-1635` - a heavy run's command cannot signal every process of the account

The heavy guard SHALL start its command under a seccomp filter that answers `kill(-1, SIG)` with EPERM and passes every other `kill`, and SHALL print `heavy guard: runs unshielded: REASON` when the filter cannot be installed. The guard itself stays unfiltered.

#### Scenario: the guarded command gets EPERM for kill(-1) {#testing/FR-1635/S1}
- **GIVEN** the guard running `sh -c 'kill -0 -1; kill -0 $$'`
- **WHEN** it runs
- **THEN** the first kill fails, the kill of the shell's own pid succeeds, nothing is recorded as a signal, and the same script without the guard still signals its own pid
