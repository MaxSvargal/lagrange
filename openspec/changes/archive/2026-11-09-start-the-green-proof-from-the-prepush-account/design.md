## Context

`deployment/FR-258` has the hook start the proof as the prepush account through `lagrange-as`, which only root may use. The account already lingers (`deployment/FR-250`), so a user unit of the account runs without a login.

## Decisions

### D1. The hook records, the account proves

A file in the mirror is the whole interface. The pusher already writes into the group-writable mirror, so no privilege is added. The write is a temporary file moved into place, so the path unit never sees a partial sha.

### D2. A failed write leaves the marker the loop status reads

The existing `lagrange-green-failed` marker carries `<sha><TAB><reason>`; a request that could not be written uses the same row, so the red-main line names it (`coding-loop/FR-238`).

### D3. A path unit and a oneshot service, installed as the account

`PathChanged` on the request starts the service. The service reads the sha from the request and runs `lagrange-green`, which serialises on its lock and proves the mirror's current `main` tip, so a burst collapses to one proof. The service shell loops until the request equals the sha it last proved, because systemd does not re-trigger an active oneshot and `PathChanged` is edge-triggered, so a push that lands during a proof would otherwise wait for the next push. The units are written into the account's `~/.config/systemd/user`, the enable link into `paths.target.wants`, and `daemon-reload` with `enable --now` runs through `lagrange-as` only when a file or the link changed, so a second converge changes nothing.

## Enforcement

- `deployment/FR-262/S1` to `S4`: `packages/lagrange_host/test/loop_host_prepush_test.exs`, the real role and hook over a real bare mirror and pushes.
