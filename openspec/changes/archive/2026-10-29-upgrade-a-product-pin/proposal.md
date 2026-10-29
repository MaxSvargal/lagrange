## Why

A product pins Lagrange as one git dependency, `{:lagrange, git: ...,
ref: "<sha>"}`, and takes each package by path under `deps/lagrange`
(Reelsberry `mix.exs:56-60`). A pin bump is a hand edit of the ref, `mix
deps.update lagrange`, reading five hand-written CHANGELOGs for what moved,
and fixing what broke. Only `lagrange_gen.upgrade` rewrites code, and only
for generated apps. `mix igniter.upgrade` computes the from and to versions
from Hex, and a ref pin has none.

The one-pin fallbacks in `add-the-extension-contract` and
`rename-effects-to-outbox` assume products move within one pin. Nothing
helps them do so.

Depends on: `install-extensions-with-igniter`.

## What Changes

- `mix lagrange.upgrade <ref>` rewrites the pin's ref, runs `mix
  deps.update lagrange`, then runs `<package>.upgrade <old> <new>` for each
  package the product uses that ships one, as Igniter composes upgraders.
- It runs the product's `precommit` and prints each failing step with its
  fix.
- It writes the commit message to a file: the new ref, `git log --oneline
  <old>..<new>` limited to the packages the product uses, and each such
  package's CHANGELOG lines added between the refs.
- `--dry-run` prints the diff and the message without writing; `--json`
  prints the steps and their results.
- A package with a breaking change ships an upgrader in the same commit,
  named by its CHANGELOG entry.

## Non-Goals

- Hex releases and semantic versions. Products pin a ref.
- Committing. The product reviews the diff and commits.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-075`, a pin bump in one command.

## Impact

`mix lagrange.upgrade` in `lagrange_gen`; upgraders for the renames in
`rename-effects-to-outbox`, `add-the-extension-contract` and
`split-the-platform-package`.

## Consumers

- axonn: its next pin bump.
- Reelsberry: its next pin bump.

Cost: one task that composes existing ones. Escape hatch: the hand steps
still work.
