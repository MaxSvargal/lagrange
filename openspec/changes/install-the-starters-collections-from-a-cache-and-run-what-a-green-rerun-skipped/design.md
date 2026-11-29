## Context

`packages compile alone` builds the starter product in `tmp/starter` and runs its stages in turn
(`ops/lib/starter.ex:46` to `:54`), the generated playbook's syntax check among them. A converge installs the
playbook's collections through `uvx ansible-galaxy collection install` into a fresh directory renamed into place
(`packages/lagrange_host/lib/lagrange_host/tools.ex:43` to `:61`). The gate schedules each step when its needs are
done and blocks a step whose need failed (`packages/gatehouse/lib/gatehouse/gates.ex:245` to `:268`); the overload
rerun replaces the failed result later (`packages/gatehouse/lib/gatehouse/gates/overload.ex:136`).

## Evidence

All from `/home/dev2/orch/prepush-train95-1127.log` (read with `sudo -n -u dev2 cat`, 971 lines; copy in
`/home/dev1/lanes/lgdrafts-1128-train95.log`):

1. Line 3: `lane-gate: run 20261127T224740Z-3646604 of lagrange, gate prepush, tree ac602b0dfdf1..., running`.
2. Line 87: `starter product: mix host.converge --dry-run -- --syntax-check failed`; lines 103 to 115 download four
   collections from `https://galaxy.ansible.com/api/v3/plugin/ansible/content/published/collections/artifacts/`.
3. Line 124: `ERROR! Failed to download collection tar from 'default' due to the following unforeseen error: HTTP Error
   502: Bad Gateway. HTTP Error 502: Bad Gateway`; line 129: `** (RuntimeError) ansible-galaxy exited 1 installing
   /home/gate/lane-gate/lagrange/tmp/starter/_build/test/lib/lagrange_host/priv/ansible/requirements.yml`, raised at
   `lib/lagrange_host/tools.ex:65` from `lib/mix/tasks/host.converge.ex:179` (lines 130 and 131).
4. Line 136: `red: packages compile alone failed after 210.6s; an overload red: it reruns once and the gate goes on`;
   line 917: `==> packages compile alone: failed at load 128.82 over ceiling 96 on server-ajhrku.localdomain; rerunning
   it once`.
5. Line 922: `packages compile alone  ENVIRONMENT (overload)  210.6  16 MB  overload: failed on ..., load 128.82/96, 211
   s; passed on ..., load 66.57/96`.
6. Lines 963 and 964: `affected  skipped, packages compile alone failed` and `test.quarantine  skipped, packages
   compile alone failed`.
7. Line 968: `** (Mix) prepush: 0 failed, 2 skipped: affected, test.quarantine`; line 970: `... tree ac602b0df...,
   exit 1`.

The red was a Galaxy outage, reported as an overload because the seat's load was over its ceiling at the time. Either
way the cause was outside the tree.

## Decisions

### D1. One collections cache per user (`testing/FR-1599`)

`Tools.ensure_dir` installs into `~/.cache/lagrange/collections/<sha256 of requirements.yml>` under the existing
fresh-dir-and-rename scheme and points the tree's `.collections` at it (a symlink). The stamp check reads the cache.
The generated tree, the lane-gate seats and a host converge share it. Rejected: vendoring the collection tarballs
into the repository, which adds about 30 MB of third-party files to every clone.

### D2. A green rerun reschedules what it blocked (`testing/FR-1600`)

When `Overload.rerun/3` returns a passed result, the gate turns every result blocked only by that step back to
pending and runs it as it would have run, before `close/5`. A step blocked by another red stays blocked.

### D3. No failed step means environment (`testing/FR-1601`)

`report/2` raises a red only when a result is `:failed`. A gate with skipped steps and no failed one writes the
skipped list as environment and exits 75, so a train requeues instead of naming a culprit. D2 makes this rare; D3
keeps any remaining case from looking like a code red.

## Risks / Trade-offs

- A cache shared by concurrent runs: the rename into place already makes installs atomic; a half-written cache cannot
  carry the stamp.
- D2 lengthens a gate by the unskipped steps; they were due anyway.
