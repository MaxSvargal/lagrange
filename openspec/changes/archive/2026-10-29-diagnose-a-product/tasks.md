## 1. Doctor

- [x] 1.1 The boot-check runner returns every result with its fix text; `boot!/0` raises on the first failure as before. Verify: test keyed `platform/FR-073/S1`; oracle: the result list for a product with two broken keys.
  - Decided 2026-10-29: the runner stays in `Lagrange.Platform.Application` (`lagrange_model_access`), and so does the task: `lagrange_platform` cannot reach the runner, which names the engine's checks, without a reverse dependency. Both move with the runner in `split-the-platform-package`.
  - Decided 2026-10-29: every check is named (`product`, `identity_base_url`, ..., `delegated_cli`, `stop_grace`, then `Extension.name`), and `boot!/0` runs the delegated CLI and stop-grace checks in the same list, so one raise names every problem; a check that raises is a failure with its message. `boot!/0` still raises once listing every failure, as `platform/FR-068/S3` requires.
  - Decided 2026-10-29: the stop-grace message names its keys and no longer prints their values, so no check prints a value.
  - Fault injection 2026-10-29: dropping the product check from the runner turns `platform/FR-073/S1` and `S2` red.
- [x] 1.2 `mix lagrange.doctor` with `--json`, `--env` and `--skip`. Verify: tests keyed `platform/FR-073/S2`, `S3`; oracle: exit status and the decoded JSON.
  - Decided 2026-10-29: a result is `check`, `status` and `fix` (the check's message, `nil` when it passes); `--skip` prints `skip CHECK`. `--env ENV` re-runs the task under `MIX_ENV=ENV`, so Mix's own `app.config` reads that env's config and `runtime.exs` from the shell's environment; it takes no env-file option, since a host's secrets never leave the host.
  - Decided 2026-10-29: S1's missing required key is the kernel's `identity_base_url`: with no `product:` the default set runs, and none of its extensions declares a required key.
  - Fault injection 2026-10-29: ignoring `--skip` turns the skip test red; exiting zero on a failure turns `platform/FR-073/S1` and `S3` red.
- [x] 1.3 `mix host.deploy` runs the doctor before the slot switch. Verify: a rehearsal deploy with a missing key stops before the switch, naming the key.
  - Decided 2026-10-29: the doctor runs on the host, where the release's env is: the slot setup unit (and the in-place setup unit) runs `bin/<release> eval 'Lagrange.Platform.Application.doctor!()'` as `ExecStartPre`, so a failing check fails setup, which `release.sh activate` already treats as "stop before the switch". On that failure `release.sh` prints the unit's last journal lines, so the failing key shows in `mix host.deploy`'s output. A workstation run would lack the host's secrets and refuse every deploy.
  - Verified with the `release.sh` harness (stub `systemctl`, `journalctl`): a failing doctor leaves `current` on the old release, starts no slot and prints the key; the rehearsal's `--no-start` path runs no units, so it cannot exercise this.
  - Operator: on the host, confirm the deploy account can read the setup unit's journal (otherwise the lines are missing and the message still points at `journalctl`), and that the first deploy after the pin bump passes the doctor.
  - Fault injection 2026-10-29: dropping the journal tail from `release.sh` turns the stop-before-switch test red.
- [x] 1.4 Usage rules and CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
  - Decided 2026-10-29: the doctor is documented in `lagrange_platform/usage-rules/extensions.md` beside the boot checks it runs; `lagrange_model_access` and `lagrange_host` have no CHANGELOG, so the platform's entry names the task.
