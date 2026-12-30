## Context

The loop play converges `base`, `toolchain`, `access`, `databases`, two parts of `confinement` and `loop_host` (`packages/lagrange_host/priv/ansible/roles/roles.exs`). `access` writes the sshd drop-in `00-<product>-hardening.conf` (`deployment/FR-013`), on 130 `00-lagrange-loop-hardening.conf`. The fleet file (`deployment/FR-478`) names every host by `owner@address`; `mix host.converge` passes its derived values as `lagrange_fleet`.

## Evidence

Read on 130 on 2026-12-04, read-only: `systemctl is-active fail2ban` active; `/etc/fail2ban/jail.d/defaults-debian.conf` enables `[sshd]` with `banaction = nftables`, `backend = systemd` and the package's defaults (`maxretry` 5, `findtime` 10m, `bantime` 10m). The owner reports root tried from 102.88.137.80 about every 3 minutes: 3 or 4 tries per 10 minutes, under the ban.

## Decisions

- **D1. fail2ban, not sshguard.** The brief allows fail2ban where it is already used; 130 already runs it from the package, and two log watchers banning the same addresses would only confuse the ban list. The role takes it over with its own `jail.d` file, which wins over the package's `.conf` by its `.local` suffix.
- **D2. Slow attackers are caught by a long window.** `findtime = 1d`, `maxretry = 3`, `bantime = 1h` with `bantime.increment` up to `4w`, `mode = aggressive` (also counts pre-auth disconnects). A person who mistypes three times in a day is banned an hour; the fleet's and the operator's addresses never are.
- **D3. The allowlist comes from the fleet file**, through a new derived value `addresses` in `LagrangeHost.Fleet.derive/2`, so no address is written into the package; the operator's addresses are `lagrange_ssh_guard_allow`, a host variable.
- **D4. AllowUsers is computed, and the people are a host variable.** The roles know the converge's login (`ansible_user`), the loop owner, the loop operator and the agent accounts (`lagrange_loop_claude_accounts[].user`); the people (dev1, dev2, vetin on 130) are `lagrange_ssh_extra_users`. The variable keeps the platform's `lagrange_` prefix (the brief's `ssh_extra_users`). A host that is no loop host and sets no extra user gets no AllowUsers line, so a product host keeps its behaviour.
- **D5. The converge refuses a lockout instead of making one.** Before the drop-in is written, every account with a non-empty `/home/<name>/.ssh/authorized_keys` must be in the list, or the play stops naming the accounts and the variable, with no file changed. It prints `AllowUsers: adds ...; removes ...; then ...`, or `unchanged`, before applying.
- **D6. The drop-in becomes a template validated by `sshd -t -f`.** The same text plus the AllowUsers line; a result sshd refuses is never written.
- **D7. One shell script for the backup run, installed by the role.** The roles ship their host programs from `files/` (`loop_host/files/lagrange-disk-keeper` and others); this is that, not a hand-placed bridge. It reads its settings from an environment file the role writes.
- **D8. Bundles and custom-format dumps.** `git bundle create --all` per bare repository (`git bundle verify` before it leaves); `pg_dumpall` writes only plain SQL, which `pg_restore --list` cannot read, so the run takes `pg_dumpall --globals-only` for roles and `pg_dump -Fc` per database, each checked with `pg_restore --list`. A repository with no ref is named in the event, not failed.
- **D9. One `tar` over SSH per day, checked there, then rotated there.** The target needs only `sh`, `tar` and `sha256sum`; the day's directory is written as `<day>.part` and renamed once `SHA256SUMS` checks, then all but the newest 7 `YYYY-MM-DD` directories go. A rerun on the same day replaces that day.
- **D10. The key is made once on the host and printed**, the fleet key's pattern; the repository holds no key and no target.
- **D11. A failed step fails the run after the rest went**: the event's `status` is `failed` with each failure named and the unit exits 1, which the health pass's failed-unit check reports.

## Reuse record (Principle XI)

Candidates: the product `backups` role (restic, pgBackRest, rclone; it serves a product's database and object store, needs a repository passphrase and a bucket, and is not in the loop play), `loop_host` mirror forwards (`deployment/FR-303`, they push a branch to its next host but keep no history of a day and no database), the fleet key (`deployment/FR-480`, reused as the pattern for the backup key). The new role reuses the fleet file for the allowlist and the role-shipped script pattern of `loop_host`.

## Risks / Trade-offs

- [An account a person logs into is not listed] -> the converge refuses before writing (D5); one with no key under `/home` cannot log in by key anyway.
- [fail2ban bans a person working from a new address] -> one hour on the first ban; the operator's addresses go in `lagrange_ssh_guard_allow`.
- [The firewall role's ruleset reload drops fail2ban's nftables table on a product host] -> bans fail until fail2ban restarts; not measured, and the loop play runs no firewall role.
- [A large mirror makes a long run] -> the unit runs at `Nice=19`, idle I/O, a 3 h limit, at 03:30 with a 15 min spread.
