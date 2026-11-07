## Why

Products learn what the platform lacks before the platform does. On 2026-11-08 Axonn needed public replacements for internal modules, a canary that ran every precommit step, and a lock aligned with the test template. Each need reached Lagrange as a chat message to the owner, and the Lagrange orchestrator had no queue to triage them from, no place to record a decision and no way to see that a second product had the same problem. A request in a chat is lost when the session ends (`hand-the-orchestrator-to-a-fresh-session`).

## What Changes

- **A product proposes on a branch.** A product orchestrator (RESHER, Axonn, Reelsberry) pushes `intake/<product>/<slug>` to the Lagrange server mirror. The branch holds exactly one draft change under `openspec/changes/` and no other file.
- **The draft carries its evidence.** Its proposal has a `## Source` section (the product, the run or commit, the person or loop that raised it) and an `## Evidence` section whose figures are `MEASURED <date>`. A draft without both is refused.
- **The mirror's pre-push hook enforces the shape.** It refuses a push to `intake/*` that touches a path outside the one change directory, that holds more than one change, or that lacks either section. A Lagrange source file in an intake branch is the most common refusal and the message says to write it as a task instead.
- **A second product adds to the same branch.** A product with the same problem pushes its own `## Evidence` entry onto the existing branch, naming itself, rather than opening a second branch.
- **The Lagrange orchestrator triages every loop.** For each open branch it merges duplicates, then approves, queues or rejects with a reason, and writes the decision and the release tag that carries it back into the draft (`## Decision`). The decision goes in the shared decision log (`split-the-platform-and-product-orchestrators`).
- **A loop opens a branch on its own.** When the same correction repeats N times in a product's loop (N set in the product's `loop:` settings), the loop writes the intake draft from the recorded corrections, citing their ids as evidence.
- **`blocking` first.** A branch labelled `blocking` says the current stable tag breaks a product (`pin-products-to-a-stable-release-tag`). Triage handles those before any other branch.

## Non-Goals

- Product code landing in Lagrange through intake. Intake carries a proposal, never an implementation.
- Auto-approval. The Lagrange orchestrator decides, and a person's standing approvals still apply.
- A web form or issue tracker. A branch in the mirror is the whole interface.
- Changing how Lagrange's own lanes propose changes.

## Impact

- The mirror's `hooks/pre-push` (host role `loop_host`) and its test; `mix gatehouse.openspec.status` learns the `## Source` and `## Evidence` check for intake drafts.
- The Lagrange orchestrator skill gains a triage step in the loop start.
- The loop: a repeat-correction counter and an intake writer.
- Capability: `coding-loop`.

## Consumers

- `packages/gatehouse/priv/githooks/pre-push`, the hook shape the mirror's hook follows, which calls the new `ops/lib/intake.ex` and the orchestrator's triage.
  Cost: one more hook run per push to `intake/*`, a file read and a diff listing.
  Escape hatch: a push to any other branch skips the check, and an owner can push `intake/*` with the hook's documented bypass recorded in the decision log.
- RESHER, Axonn and Reelsberry orchestrators, which push proposals instead of messaging the owner.
  Cost: each writes a draft in the change format.
  Escape hatch: a product that does not want to propose keeps doing nothing, and the platform is unchanged.
