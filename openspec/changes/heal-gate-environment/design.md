## Context

`mix lagrange.upgrade` builds a redirect (`redirect/1`) so Mix fetches the
new pin from the local checkout, and passes it to the handed-off child
(`hand_off/4`). The pushed-ref check `tips!/2` ran `git ls-remote` with
the process environment, so in the child it read the checkout. Tests may
not `put_env` (`test_put_env` gate), so the scenario starts the task as a
child process with the redirect in its `env:`, the way the hand-off does.

`Gatehouse.HeavyRun.DockerDisk.check!/1` reads free disk through a
throwaway container and raises below the floor.

## Decisions

- **Clear only `GIT_CONFIG_COUNT`.** Git ignores the `GIT_CONFIG_KEY_n`
  pairs without a count, so one unset removes the redirect; other git
  settings (proxy, credentials) stay.
- **Reclaim only what nothing uses.** Stopped containers, the build cache
  and dangling images are rebuilt or recreated on demand. Volumes may hold
  a test database a running lane uses; tagged images are what lanes pull.
- **Reclaim inside the heavy-run turn.** The turn already serialises heavy
  runs on the machine, so a prune never races another lane's build.
- **A test override for the commands.** `Gatehouse.Config.put_override(:docker_reclaim, fun)`
  stands for the prune commands, as `:docker_free_bytes` stands for the
  probe; the probe override takes a list for before and after readings.

## Risks

- A prune can take a minute on a large cache; it runs only below the
  floor, where the run would have stopped anyway.
