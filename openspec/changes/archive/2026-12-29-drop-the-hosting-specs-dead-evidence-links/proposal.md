# Proposal: drop-the-hosting-specs-dead-evidence-links

Blast radius: contained

## Why

`freeze-the-platform-foundations` brought seven requirements of the hosting capability from Axonn, each with an `Evidence:` line that links an archive of Axonn's repository. Those archives are not in this repository, so `mix openspec.check` fails its evidence step on seven links that nobody here can open.

## What Changes

- Seven requirements of `hosting` lose their `Evidence:` line: `sandbox/FR-104`, `sandbox/FR-114`, `sandbox/FR-115`, `sandbox/FR-230`, `sandbox/FR-238`, `sandbox/FR-239` and `sandbox/FR-255`. Their obligations and scenarios stay word for word.

## Impact

- `openspec/specs/hosting/spec.md`. No code and no behaviour changes.

## Out of Scope

- The three `Evidence:` lines whose archives are in this repository.
