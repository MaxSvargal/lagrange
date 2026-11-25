## Context

The `access` role writes a drop-in `00-<product>-hardening.conf`
(`packages/lagrange_host/priv/ansible/roles/access/tasks/sshd.yml`) and reads
`sshd -T` back. sshd takes the first value of a keyword and reads
`sshd_config` top to bottom, expanding `Include` where it stands. So a drop-in
wins only against files read after it. It loses to a keyword above the
`Include`, and a `00-` name does not beat a lower number that sorts the same
or a main-file line above the `Include`.

## Evidence

- Measured 2026-11-24 on 130.17.17.61: converge failed with `sshd -T does not
  report 'permitrootlogin no'`. `/etc/ssh/sshd_config` line 3 `PermitRootLogin
  prohibit-password`, line 15 `Include /etc/ssh/sshd_config.d/*.conf`, line 45
  `PermitRootLogin yes`; `/etc/ssh/sshd_config.d/10-resher.conf` set
  `prohibit-password`.
- Measured the same day: after the orchestrator commented those lines
  (backup `sshd_config.bak-202611240xxx`, `sshd -t`, reload) the read-back
  passed. The key holder of root also has a `dev2` login with sudo.
- Read in the tree at 8712d72ee0: `tasks/sshd.yml` handles only
  `50-cloud-init.conf`; `defaults/main.yml` lists five hardened keywords in
  `lagrange_sshd_effective`; `handlers/main.yml` runs `sshd -t` and then one
  reload for any `Reload ssh` notification; `files/00-product-hardening.conf`
  names the first-value rule in its header.
- Searched open drafts, approved changes and `origin/draft/*` for `sshd`,
  `PermitRootLogin` and hardening: `converge-one-role-of-a-host-by-its-tag`
  only lists the `access` tasks by tag; `limit-open-changes-and-reserve-a-hardening-share`
  is about work shares. None edits the role's sshd tasks, so this is a new change.

## Decisions

### D1. Comment out, never delete, and only above the first Match

Each active line whose keyword is in `lagrange_sshd_effective` becomes
`# lagrange-superseded: <original line>`. The task is `ansible.builtin.replace`
with `before: '^\s*Match\s'` so a keyword inside a `Match` block, which is
conditional and never the global first value, is left alone. The pattern is
case-insensitive and takes the `Key value` and `Key=value` forms. Alternative:
delete the lines (rejected: the original value is lost to the next reader).
Alternative: move the `Include` to line 1 (rejected: it rewrites a
distribution file and does not help a drop-in that sorts before `00-`).

### D2. Which files

`lagrange_sshd_config` (`/etc/ssh/sshd_config`) and every `*.conf` in
`lagrange_sshd_config_dir` (`/etc/ssh/sshd_config.d`) found by
`ansible.builtin.find`, except the role's own drop-in. sshd includes only
`*.conf` there, so other names are no first-value risk. Both paths are
defaults so a test points them at a temporary tree.

### D3. A backup, a validation, one reload

`replace` runs with `backup: true`, which writes a dated copy
(`<file>.<pid>.<date>~`) only when the file changes, and `validate: sshd -t -f
%s`, so a result sshd refuses is never written. Each edit notifies `Reload
ssh`; the handler already runs `sshd -t` and then reloads once, and the role's
`flush_handlers` comes after the drop-in copy, so a converge reloads once.
Alternative: `lineinfile` per keyword (rejected: one edit and one backup per
keyword, five reloads' worth of work).

### D4. Refuse when nothing else can log in

Before any edit the role resolves the members of each group in
`lagrange_sudo_groups` (default `sudo`, `admin`) with `getent`, drops `root`,
and reads each account's authorized-keys files. The path comes from
`sshd -T -C user=<name>,host=localhost,addr=127.0.0.1` (`authorizedkeysfile`,
with `%h`, `%u` and `%U` expanded), so a host that moves the key files (the
persons role does) is read where sshd reads. An account counts when a file
holds at least one line starting `ssh-`, `ecdsa-`, `sk-` or with options before
such a key type. The task fails with
`sshd hardening refused: no non-root account in <groups> holds an authorized
key; FR-013 needs a replacement login before root login is refused`. This
stands beside the `lagrange_admin_verified` flag: the flag says the bootstrap
proved a login once, the guard says one exists now. Alternative: only the flag
(rejected: it cannot see a later removal of the only key). Alternative: a real
SSH login from the controller (rejected: the play cannot always reach itself
and the bootstrap already does it).

### D5. The read-back stays unchanged

The `sshd -T` assertion is the proof that the edit worked; no new proof is
added. A keyword that still loses (an `Include` from a file outside the
directory, say) fails there, by name, as it does today.

## Risks / Trade-offs

- [A site keeps a value on purpose, for example RESHER's `10-resher.conf`] ->
  the line is commented, not lost, and the backup holds the file; the hardened
  value is the product's contract (`deployment/FR-013`).
- [The guard blocks a host with only a key on a user outside the sudo groups]
  -> that is the lockout case; `lagrange_sudo_groups` names more groups.
- [`sshd -t -f %s` on a fragment] -> a drop-in is keywords only and parses
  alone; a fragment that does not parse stays unedited and the read-back
  names the keyword, which is today's behavior.
