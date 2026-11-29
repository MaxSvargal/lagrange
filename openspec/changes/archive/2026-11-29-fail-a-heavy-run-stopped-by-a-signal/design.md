## Evidence

`~/.claude/orchestrator/prepush-lagrange-tests-1125b.log` on the
operator's machine, 2026-11-25:

```
19:08:59.917 [notice] SIGTERM received - shutting down
19:08:59.939 [notice] SIGTERM received - shutting down
heavy run 1795633421819987-4c51: exit 0
PREPUSH-EXIT 0
prepush has no recorded pass on 1b0327c0b...
PUSH-EXIT 1
```

The run was stopped by the orchestrator with `systemctl --user stop` on its
`gatehouse-heavy-*` and `lagrange-lane-gate-*` units. Erlang's default
SIGTERM handler calls `init:stop/0`, which halts with status 0, and
`Gatehouse.HeavyRun.Remote.listen/5` passes the ssh exit status on as the
run's verdict.

## Decisions

- Both parts: the signal handler fixes the status at its source, and the
  result check keeps any other early exit (a crashed ssh relay, an OOM
  kill of a child) from reading as green.
