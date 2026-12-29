## ADDED Requirements

### Requirement: `deployment/FR-9355` - a mirror refuses settings on main its loop checkout cannot read

The `loop_host` role SHALL write `lagrange-settings-check` in the mirror of each row with a loop checkout, naming the
checkout's compiled libraries (`lib=`) and the ref it judges (`ref=refs/heads/main`), and SHALL remove it from every
other mirror. The mirror's pre-receive hook SHALL load a pushed `.gatehouse.exs` of that ref whose blob changed with
`Gatehouse.Config.check/1` from those libraries and SHALL refuse the push with the commit, the ref and the refusal.
A push of another ref, of an unchanged `.gatehouse.exs`, or one whose check cannot run SHALL be admitted, the last
with a warning.

#### Scenario: unreadable settings on main are refused {#deployment/FR-9355/S1}
- **GIVEN** a mirror with the hook and a check file naming libraries that hold gatehouse
- **WHEN** a push of `main` sets `.gatehouse.exs` to `[no_such_setting: true]`
- **THEN** it is refused naming the commit, `refs/heads/main` and `no_such_setting`, and `main` does not move

#### Scenario: other refs, unchanged settings and an unrunnable check pass {#deployment/FR-9355/S2}
- **GIVEN** the mirror of S1
- **WHEN** a push of `main` leaves `.gatehouse.exs` alone, a lane branch carries the refused file, and then `main`
  carries it while the check file names libraries that do not exist
- **THEN** each push is admitted, the last with "lagrange-settings: warning: admitted unchecked"
