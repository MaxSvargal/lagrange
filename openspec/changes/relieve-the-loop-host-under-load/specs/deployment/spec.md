## ADDED Requirements

### Requirement: `deployment/FR-2639` - every VM the roles start, and every login shell, runs with busy-wait off

`lagrange-as` SHALL start every command with `ERL_AFLAGS` holding
`+sbwt none +sbwtdcpu none +sbwtdio none`, after the `ERL_AFLAGS` it keeps
(the caller's with `-e` or as the same account, else none), and SHALL add
nothing when that value already holds `+sbwt`. The loop_host role SHALL
install `/etc/profile.d/lagrange-busy-wait.sh`, which adds the same flags to
a login shell's `ERL_AFLAGS` once and leaves a value holding `+sbwt` as it is.

#### Scenario: lagrange-as turns busy-wait off and keeps an operator's value {#deployment/FR-2639/S1}
- **GIVEN** a caller with no `ERL_AFLAGS`, then `+S 4:4`, then `+sbwt short`
- **WHEN** `lagrange-as` runs a command as the same account, with no flag, `-n` and `-e`
- **THEN** the command sees the flags, then `+S 4:4` and the flags, then `+sbwt short`

#### Scenario: a login shell turns busy-wait off once {#deployment/FR-2639/S2}
- **GIVEN** the profile file the role installs in `/etc/profile.d`
- **WHEN** a shell sources it once and twice with no `ERL_AFLAGS`, once with `+S 8:8` and once with `+sbwt short`
- **THEN** it holds the flags once, `+S 8:8` and the flags, and `+sbwt short`
