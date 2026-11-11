## Why

No gate looks for a credential in a file or a commit. Recordings are redacted before they are stored (`agents/FR-422`, `Lagrange.Engine.Executor.Recording.Secrets`), but a key that an agent or a person writes into a source file, a fixture, a config or a doc reaches every push unchecked. Lanes write many files without a person reading each one, and pushes go to the dev-server mirrors and on to the loop host, so a leaked key travels before anyone sees it. Products have the same gap, and the product preset carries nothing for it.

This change is security work, so its approval is the owner's (standing permissions, "Not granted").

## What Changes

- A `secrets` gate step runs gitleaks, pinned in `mise.toml`, over the changed files that still exist, with gitleaks' default rules extended by the repository's `.gitleaks.toml`. A finding fails the step and names the path, line and rule. The value is redacted and reaches no output, ledger row or event.
- `.gitleaks.toml` allowlists fixture paths and test values, and each entry carries a `description` giving its reason. An entry without one fails the step.
- `mix gatehouse.secrets --range A..B` scans the commits of a range, and `.githooks/pre-push` runs it for each pushed branch. A key that was added and then removed inside the pushed commits is still refused, because the push publishes the history.
- The product preset's precommit gets `secrets`.
- Where gitleaks is absent, precommit records the step as skipped with the install command, so a fresh product still passes (`testing/FR-1185`). The push, where content leaves the machine, fails until gitleaks is installed.

## Non-Goals

- Rotating a key that is found. The first full-history scan (task 3) reports findings to the owner and fixes nothing itself.
- Agent transcripts and recordings. `agents/FR-422` already redacts them.
- A Lagrange-written scanner. The engine's deny-list holds seven patterns, while gitleaks keeps a maintained rule set with entropy checks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: ADDED `verification/FR-1182`, a changed file holding a credential fails the gate, and `verification/FR-1183`, a push is refused when its commits hold a credential.

## Impact

- `mise.toml`: `gitleaks`.
- `packages/gatehouse/lib/gatehouse/steps.ex`: `step(:secrets)`, `guards: :security`.
- `packages/gatehouse/lib/gatehouse/secrets.ex` and `lib/mix/tasks/gatehouse.secrets.ex`: new.
- `packages/gatehouse/lib/gatehouse/preset.ex`: `:secrets` in `@product_precommit`.
- `packages/gatehouse/lib/gatehouse/planner/diff.ex`: a `secrets` row.
- `.gitleaks.toml`: new, with the fixture allowlist of task 3.
- `.githooks/pre-push`, `ops/lib/gates.ex`.
