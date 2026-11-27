## Evidence

MEASURED 2026-11-23 09:05 to 09:25 MSK, read only, on 178.172.172.255 as
`gate`:

| What | 1316673 | 1794228 |
|---|---|---|
| Started | 2026-11-22 09:08:36 | 2026-11-22 10:03:28 |
| Elapsed at 09:20 | 86,767 s | 83,476 s |
| Parent, session, group | 1, 1316486, 1316486 | 1, 1794067, 1794067 |
| Children | `sleep 5` only | `sleep 5` only |
| Kernel wait | `do_wait` | `do_wait` |
| fd 0, 1, 2 | `/dev/null`, pipe, `/dev/null` | the same |
| Incoming bundle left | `lane-gate-resher-incoming-1316486.bundle` | `...-1794067.bundle` |
| Session pid alive | no | no |

- The installed script equals `origin/main` (md5 `e3b86c9c...`), installed
  2026-11-22 14:05 MSK, after both started. Every version since
  `8f1e4f863` (2026-11-20) stops the copier in `cleanup` on any trapped
  exit, so the old text does not explain the survivors.
- `journalctl -k` on 178 has no OOM kill from 2026-11-22 09:00 to
  2026-11-23 09:10.
- dev1 side: the clients waited until the orchestrator stopped them at
  about 09:05 MSK; the 14400 s wall time (`LANE_GATE_MAX_S_HEAVY`) and the
  3600 s precommit wall did not end them.

## Decisions

### D1. The copier checks its entry, not only its writes

`copy_log` gets the entry pid (`$entry`, already set at line 139) and, each
poll before it reads the log, ends when `kill -0 "$entry"` fails or
`ps -o ppid= -p $$` is no longer `$entry`. The parent test covers pid
reuse: a reparented copier cannot get its entry back. Exiting closes the
copier's copy of the session's output; it is the last holder, so sshd sees
end of file and closes the channel.

Rejected: a wall time on the copier (a long prepush copier would need the
heavy wall, and a killed entry would still leave a copier for hours);
`setsid` per copier (does not stop it).

### D2. The sweep is by the bundle's pid

An entry is found dead by the pid in its incoming bundle's name, which the
entry wrote and only its own `cleanup` removes. A process qualifies for the
sweep only when all hold: same uid, command `lagrange-lane-gate REPO`,
parent 1 or the account's `systemd --user`, and its session id equals a
bundle pid that no longer lives. A copier and a watchdog of a live entry
have that entry as parent, so they never qualify.

## Risks

- A sweep at every entry start adds one `ps -eo pid,ppid,sid,args` (about
  10 ms on 178). Accepted.
- An entry started by a shell that is not the session leader has a session
  id other than its pid; the sweep then matches nothing and the copier's
  own check (D1) still ends it within one poll.
