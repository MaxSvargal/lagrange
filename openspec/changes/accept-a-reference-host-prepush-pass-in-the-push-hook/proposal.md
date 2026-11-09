## Why

`mix prepush` runs on the reference host, the Linux server, because the Mac cannot run the whole suite alike (`dash` against `bash`, Docker tiers). A pass on the server is the proof the owner trusts. The push hook on the Mac still runs the gate again before it lets a push through, so the same tree is proved twice, and the `affected` step alone took 2243 s (MEASURED 2026-11-07). A pass should travel with the commit.

## What Changes

- **A signed pass.** When `mix prepush` passes on the reference host, it writes a git note on the pushed commit under `refs/notes/prepush`, holding the tree sha, the gate list and the host name, signed with the host's key.
- **The hook accepts it.** The hook, before running the gate, fetches the note, checks the signature against the reference host's public key and the tree sha against the pushed tree, and skips the run when both hold. It prints which note it trusted.
- **Anything else runs the gate.** A missing note, a wrong tree, an unknown key or a failed signature falls back to the full run, with the reason printed.

## Non-Goals

- Accepting a pass from any host. Only the reference host's key counts.
- Replacing the canary or the stable-tag proof (`pin-products-to-a-stable-release-tag`).
- Moving the notes to GitHub. They stay on the server mirror.

## Impact

- `lagrange_ops`: the note writer in the prepush task, the verifier in the hook, a key file in the repository.
- The mirror's notes ref is fetched with `git fetch server refs/notes/prepush`.
- Capability: `testing`.

## Consumers

- `packages/gatehouse/priv/githooks/pre-push`, the hook that gains the note check through a new `ops/lib/prepush_note.ex`.
  Cost: one signature check and a notes fetch per push.
  Escape hatch: `LAGRANGE_PREPUSH=full` forces the full run.
- A developer's Mac push of a tree already proved on the server.
  Cost: none beyond the fetch.
  Escape hatch: the same variable.
