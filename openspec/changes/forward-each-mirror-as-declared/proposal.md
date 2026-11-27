## Why

No mirror on the dev server forwards to its public repository, and the
converge removes the forward hook without saying so. Read on 2026-11-20
(`platform-wiring-analysis-1120.md`, failure 2 and connection C3):

- No `lagrange_loop_repos` row declares `forward:`. The `loop_host` role
  writes `post-receive` only for a row with `forward:` or `canary:` and
  deletes it from every other row
  (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/mirrors.yml:165-168`). The converge prints nothing about it, and no mirror has a
  `forward.log`.
- The workstation stands in for the forward by hand: Lagrange's `origin`
  holds two push URLs, the public repository and the mirror, so a push
  from the Mac reaches both and a push from a loop reaches only the
  mirror.
- RESHER's public repository was 667 commits behind its mirror. That one
  is not forwarded on purpose (a person asks for each RESHER push), but
  nothing says so; the silence of a deliberate `never` and of a forgotten
  row look the same.
- The role reads a row's `forward_key`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:7`),
  and `LagrangeHost.LoopRows` refuses any row key named like a credential,
  `forward_key` included (`packages/lagrange_host/lib/lagrange_host/loop_rows.ex:23`). A per-repository key can be named nowhere, and
  one shared default key cannot be a GitHub deploy key, which opens one
  repository.

`deployment/FR-303` already says how a forward works, `deployment/FR-443`
holds `main` back until `green` reaches it (with SCR-002: a mirror without
`green` forwards `main`), and `deployment/FR-302` rewrites public URLs to
the mirror. What is missing is the declaration, the refusal of a mirror
that declares nothing, a hook removal that is said aloud, a key per
repository, a record a check can read, and the step that retires the
Mac's stand-in.

## What Changes

- **Every mirror declares its forward (`deployment/FR-467`).** A row's
  `forward:` is a URL or `{never: REASON}`. The estate's `forward: [to:
  :public]` and `forward: [never: REASON]`
  (`declare-the-estate-and-check-every-connection`, `deployment/FR-491`)
  generate those two forms, and an estate repository on a host with no
  `forward` is refused by `mix lagrange.host.playbook`. `LagrangeHost.LoopRows`
  refuses a row with no `forward:`, an empty reason or another shape
  before any command. The converge prints one line per mirror: where it
  forwards, or `never` with its reason.
- **The converge removes only its own hook, aloud, and the forward records
  what it sent (`deployment/FR-468`).** The hook carries a mark; a hook
  without it is kept and named. A removal is printed with the row's
  reason. The key is read from `~/.ssh/lagrange_forward-NAME` of the
  mirror owner, one per repository, so no row names a key. Each forward
  writes `forward.state`, one line per ref with `ok`, `failed`, `held` or
  `skipped: no key at PATH`.
- **`connect` retires the stand-in once the forward is live
  (`deployment/FR-469`).** When the mirror's `forward.state` says `main`
  went out at the mirror's `green`, `mix lagrange.platform connect`
  replaces the public remote's two push URLs with one that refuses a push
  and names the mirror remote. A `never` repository's remote is left
  alone.
- **Installing each key is a person step** (task 5.1,
  `person/001-install-the-forward-key.md`): the play installs no
  credential (`deployment/FR-303`).

## Non-Goals

- The estate's schema, reader, generator and `forward:` check row: owned
  by `declare-the-estate-and-check-every-connection`. This change reads
  its `forward` field and adds the refusal of a missing one.
- When `main` is forwarded: `deployment/FR-443` and its SCR-002, unchanged.
- Pushing RESHER or `ash_sdui` to their public repositories. Both stay
  `never` with a reason; the owner decides each push.
- Generating or moving a private key. The play never writes one.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-467`, `deployment/FR-468` and
  `deployment/FR-469`. They build on `deployment/FR-247` (the loop rows),
  `deployment/FR-302` (the rewrite), `deployment/FR-303` (the forward) and
  `deployment/FR-443` (main at green), and on `deployment/FR-459` and
  `deployment/FR-465` of the estate change. None is modified.

## Impact

- lagrange_host: `LagrangeHost.LoopRows` (the `forward:` check),
  `LagrangeHost.Platform` of the estate change (the generated `never` row,
  the refusal of a missing forward, and the `connect` step of FR-469), the
  `loop_host` role's `tasks/mirrors.yml` (the stated removal, the foreign
  hook warning, the per-repository key path) and `templates/post-receive.j2`
  (the mark and `forward.state`).
- The default `~/.ssh/lagrange_forward` key path of
  `roles/loop_host/defaults/main.yml` gives way to one path per repository.
- No new dependency, no credential in any file.

## Consumers

- RESHER (its loop host notes in `docs/agents/dev-server.md`): its mirror
  row on the dev server declares `[never: "a person asks for each RESHER
  push"]`, and its converge prints that reason.
  Cost: one estate line.
  Escape hatch: none needed; `never` is today's behaviour, said aloud.
- The dev server (the host repository's inventory): every row must
  declare `forward:` before its next converge. Lagrange `[to: :public]`,
  `ash_sdui` `[never: "a public repository; the owner decides each
  push"]`.
  Cost: one estate edit per repository; then one key per forwarded
  repository (person step).
  Escape hatch: `forward: [never: REASON]`, which keeps today's behaviour
  and says why.
- The host that runs Axonn and Reelsberry: the same refusal on its next
  converge.
  Cost: one line per repository.
  Escape hatch: `never` with a reason.
- Workstation checkouts of a forwarded repository: `connect` replaces
  their public remote's push URLs once the forward is live.
  Cost: a direct push to the public remote now fails and names the mirror
  remote.
  Escape hatch: `git remote set-url --push origin URL` by hand.
