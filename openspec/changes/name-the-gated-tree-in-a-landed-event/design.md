## Context

A train gates a merged branch, then approves and rehearses on it (`coding-loop/FR-852`), then pushes. Those later commits move the tip, and another landing can move `main` before the event is written.

## Decisions

- **D1. Three fields, each from a read.** `gated=` from the verdict's tree, `pushed=` from the push result, `main=` from `ls-remote` after the push. No field is derived from another.
- **D2. Drift as a diff of paths.** The approval commits are known; a path outside them that differs between the gated tree and the pushed one is a fault worth a name.

## Evidence

- Trainq events log on the lander host, 2026-11-27 02:59Z: `LANDED train71-1127 main=52a94f57d785`, mirror main `9866de6cc` after the approval commits. Outside this repository.
- `openspec/changes/keep-one-train-in-flight/specs/landing/spec.md` (FR-850, FR-852) places approvals after the gate.

## Risks / Trade-offs

- [One extra `ls-remote` per landing] -> a few hundred ms against a train of about 70 minutes.
