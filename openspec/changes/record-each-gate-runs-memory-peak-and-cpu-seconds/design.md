## Context

The run unit is `systemd-run --user ... --collect --pipe --wait --unit="$unit" --slice=lagrange-runs.slice`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1118`); its shell ends with
`c=$?; printf "%s\n" "$c" > "$LANE_GATE_EXIT"`. The entry runs `watch_client` beside it.

## Decisions

### D1. The unit reads its own group at its end

Before it writes `LANE_GATE_EXIT`, the unit's shell reads `/proc/self/cgroup` (the `0::` line), then `memory.peak` and
the `usage_usec` line of `cpu.stat` under `/sys/fs/cgroup` of that path, into `$lock/cost`. Read inside the unit, so
`--collect` does not lose it, and inside its own group, so no other process counts (the reason
`size-local-gate-slots-by-measured-peak` gave for not reading `memory.peak` on a shared group).

### D2. Anon at the peak by sampling

`memory.peak` is a high-water mark without its parts. The entry's watchdog, every `LANE_GATE_POLL_S`, reads the unit's
`memory.current` and the `anon` line of `memory.stat` (the group from `systemctl --user show -p ControlGroup`) and keeps
the pair with the highest current. Anon is what swap must hold when the host is short; file pages can be dropped.

### D3. One row per run

`cleanup` appends to the run log
`lane-gate: seat N of REPO GATE exit C: peak P MB, anon A MB at the peak, cpu S s, wall W s` and to
`$LANE_GATE_LOGS/runs.tsv` the row `end_iso, repo, gate, tree, exit, peak_mb, anon_mb, cpu_s, wall_s`, tab-separated.
A missing figure is `-`. The file is the host's, not tracked.

### D4. heavy status

`Gatehouse.HeavyRun.Queue.status/0` reads, for each running ticket with a unit, the unit's cgroup through
`systemctl --user show -p ControlGroup` and adds `mem CUR/PEAK MB, anon A MB, cpu S s`; a unit it cannot read gets no
figures and no error.
