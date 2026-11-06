## Context

`BrowserSandbox.exec/3` (`packages/lagrange_browser/lib/lagrange_browser/browser_sandbox.ex`)
runs one command through `ExSandbox.execute/4` and turns a nonzero exit
into `{:error, {command, status, stderr}}`, with stderr cut to its last
1000 bytes. Axonn's `Axonn.Design.Capture.Comparison.describe/1` prints
that as `the browser stopped: exit <status>: <stderr>`.

`ex_sandbox`'s Docker mechanism (1bd2998, `docker.ex:619` to `:631`)
reports `{:limit_exceeded, :memory}` only when `docker exec <ref> cat
/sys/fs/cgroup/memory.events` shows a positive `oom_kill`. That read
needs a running container. A container stopped or killed while the
command ran gives the client exit 137, the read fails, and the result is
`{:ok, %{exit_status: 137, stderr: ""}}`.

Evidence from the failure (Axonn `main` 2e15f0fe8, 2026-11-06, about
05:37 to 06:00 UTC): empty stderr; the run ended at 258 s against
`timeout_ms: 600_000`; `docker run --rm --privileged alpine:3 dmesg` over
the VM since boot shows one OOM kill, of a `tail`, outside the window. A
focused rerun passed. Candidates left: the container stopped from
outside, or the `docker` client on the host killed. Neither is
confirmed.

The first candidate gives exactly this signature. MEASURED 2026-11-06,
Docker Desktop on macOS, load 25 to 33: `docker exec <id> sleep 30`
with `docker kill <id>` sent 2 s in exits 137 with empty stderr;
`docker exec <id> cat /sys/fs/cgroup/memory.events` then fails with "is
not running"; `docker inspect` reads `exited false`; after `docker rm`
it answers `no such object`.

## Decisions

### D1. The report is read where the session is

`exec` holds the session, so it knows the mechanism and the container's
reference. A caller would have to reach into the session's sandbox to
do the same. The report runs only for exit status 137, after
`ExSandbox.execute` returns and before the caller's `close/2` destroys
the container.

### D2. One line appended to the stderr text

The error stays `{command, status, text}`. On status 137, `text` is the
cut stderr followed by one line:

    killed (exit 137): container <state>, OOMKilled <true|false>; host load <1m> <5m> <15m>

- `<state>` is `State.Status` from `docker inspect --format
  '{{.State.Status}} {{.State.OOMKilled}}' <ref>`: `running`, `exited`
  and so on.
- A daemon answer holding "no such object", in any case, gives `container gone` and no
  `OOMKilled` field.
- A mechanism other than `ExSandbox.Mechanism.Docker` gives `no
  container`.
- Any other inspect failure gives `container unknown: <first line>`.

A new tuple element was rejected: Axonn matches the three-element tuple,
and a fourth would crash its message instead of improving it.

### D3. The report never fails the error it decorates

The load comes from `/proc/loadavg` when it is readable, else from
`sysctl -n vm.loadavg`, else `host load unknown`. The inspect runs
through the `:run` stand-in in a task given 5 s; past that the line
says `container unknown: no answer in 5 s`. Nothing in the report
raises; `exec` returns the same `{:error, _}` it would have returned
without it.

## Risks

- A tenant command that prints a line starting `killed (exit 137):`
  would look like a report. The report is always the last line, and the
  status is in the tuple, so a reader is not misled about the status.
