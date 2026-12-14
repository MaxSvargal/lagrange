## ADDED Requirements

### Requirement: `deployment/FR-9178` - a mirror's forward runs once at a time per target, coalesces and ends at a timeout

The post-receive forward SHALL run at most one forward per mirror and forward target at a time, holding `flock -n` on
`forward-lock-ID` in the mirror, ID being the `cksum` of the target URL. Every push SHALL first append its deleted
refs to `forward-pending-ID`. A push that finds the lock held SHALL leave that mark and return. The forward that holds
the lock SHALL push again while a mark is left, sending the mirror's current refs and each marked deletion whose ref
is still absent. Each `git push` and `git ls-remote` of the forward SHALL end after `lagrange_forward_timeout_s`
seconds (default 300). A timeout SHALL count as a refusal: `forward.state` names each fast-forward ref
`refused: timeout` and the log line says `timed out after N s`. Every forward that exits non-zero SHALL add one to
`forward-refused-ID`, a line `COUNT SINCE URL` with SINCE the Unix time of the first refusal in the streak, and a
forward that exits 0 SHALL remove it.

#### Scenario: a push while a forward runs leaves a mark that the running forward pushes {#deployment/FR-9178/S1}
- **GIVEN** a converged mirror forwarding to a local bare target and its forward lock held
- **WHEN** a client pushes a new main and a branch, then deletes the branch, each while the lock is held, and the forward runs again after each
- **THEN** each held push leaves `forward-pending-ID` and moves nothing on the target, and the next run moves main and the branch, then deletes the branch, and removes the mark

#### Scenario: a target that does not answer ends at the timeout as a refusal {#deployment/FR-9178/S2}
- **GIVEN** a target whose pre-receive sleeps 60 s and `lagrange_forward_timeout_s: 2`
- **WHEN** a client pushes main to the mirror with `LAGRANGE_FORWARD_WAIT`
- **THEN** the push returns within 30 s, `forward.state` names main `refused: timeout`, `forward.log` says `timed out after 2 s` and `forward-refused-ID` counts 1

#### Scenario: the refusals in a row are counted and a landing clears them {#deployment/FR-9178/S3}
- **GIVEN** a target whose pre-receive refuses every push
- **WHEN** three pushes are forwarded, then the target accepts and a fourth is forwarded
- **THEN** `forward-refused-ID` counts 1, 2 and 3, and is gone after the fourth, with the target's main at the mirror's

### Requirement: `deployment/FR-9179` - a forward target does not judge again what its primary forwards

The message check of `deployment/FR-604` SHALL NOT run on a push that a forward target's guard admits because its
`lagrange-forward` option names a host listed in `lagrange-forward-target` (`deployment/FR-2043`): the mirror the push
first reached already judged its commits. Every other push SHALL be judged as `deployment/FR-604` says, including a
push with no option or an unlisted option, and a push carrying the option to a mirror with no target file.

#### Scenario: the listed forwarder passes, a direct push is judged {#deployment/FR-9179/S1}
- **GIVEN** a mirror with the hook and a pushed commit with Cyrillic in its message
- **WHEN** it is pushed with `lagrange-forward=dev` to a target listing `from=dev`, with no option and with `lagrange-forward=intruder` to that unarmed target, and with `lagrange-forward=dev` to a mirror without a target file
- **THEN** the first moves main and each other push is refused naming the sha

### Requirement: `deployment/FR-9180` - a target refused again and again raises an alert

The health collector SHALL read each `forward-refused-*` of the mirrors under `LAGRANGE_MIRROR_ROOT` and write
`forward-host.txt`, one line `REPO COUNT SINCE URL` per target refused `lagrange_health_forward_refusals` (default 3)
times in a row or refused for more than `lagrange_health_forward_behind_s` (default 1800) seconds since SINCE. An
unreadable line SHALL be skipped. The health pass SHALL raise each line as the person alert `forward:refused:REPO:URL`,
naming the count, the first refusal and the mirror's `forward.log`; the alert SHALL resolve when the line goes.

#### Scenario: the third refusal or an old one is named, others are not {#deployment/FR-9180/S1}
- **GIVEN** a mirror's streak file holding 1, 2 or 3 refusals since now, 1 refusal since an hour ago, or an unreadable count
- **WHEN** the collector runs with the defaults
- **THEN** only the third refusal and the hour-old one are written to `forward-host.txt`

#### Scenario: a mirror whose forwards land leaves no line {#deployment/FR-9180/S2}
- **GIVEN** a mirror without a streak file
- **WHEN** the collector runs
- **THEN** `forward-host.txt` is empty

#### Scenario: each line is one person alert {#deployment/FR-9180/S3}
- **GIVEN** `forward-host.txt` with no line, one line, two lines of two mirrors, or unreadable lines
- **WHEN** the health pass reads it
- **THEN** it raises one `forward:refused:REPO:URL` person alert per readable line, naming the count and the first refusal
