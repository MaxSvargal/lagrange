# Measurements

The newest record behind each rule in the other pages, one line each, so a
reader who wants the rule reads the rule first. Full records, and every
record older than the current month, are in
[`docs/measurements/2026.md`](../measurements/2026.md) under the same
headings, or in the change a pointer names.

A product's own suite figures live in that product's copy of this page.

## From [`testing.md`](testing.md)

### Package suites under load ("Tiers", `:benchmark`; `testing/FR-1025`)

MEASURED 2026-11-05: 20 runs green. Record: `keep-the-package-suites-honest`.

### Gate steps and the Rust question (`testing/FR-1055`)

MEASURED 2026-11-05: no step pays to rewrite. Record: `scan-the-repository-once-per-gate-run`.

### A no-op root compile (`testing/FR-1053`)

MEASURED 2026-11-05: 9.26 s to 1.71 s. Record: `keep-a-no-op-compile-from-rewriting-the-build`.

### The boundary step without forced compiles (`testing/FR-1054`)

MEASURED 2026-11-06: 235 s to 73 s. Record: `check-boundaries-without-recompiling-every-package`.

### The package surface scan from cached facts (`testing/FR-1052`)

MEASURED 2026-11-05: 12.8 s to 2.9 s. Record: `cache-the-package-surface-scan-by-content`.

### Disk floors and lane footprint (`testing/FR-1057`)

MEASURED 2026-11-06: a `_build` 470 MiB. Record: `keep-lanes-from-filling-the-disk`.

### A hand-back from parked builds ([`testing-runs.md`](testing-runs.md))

MEASURED 2026-11-13: 401 s, then 253 s. Record: `prepare-a-worktree-once-per-lock` 4.1.

### The loop package's suite ([`testing-runs.md`](testing-runs.md), "What bounds a hung test")

MEASURED 2026-11-14: no default timeout needed. Record: `2026.md`.

### Test closures and the affected selection (`testing/FR-001`, `testing/FR-1296`)

MEASURED 2026-11-16: 156 tests, not 1612. Record: `select-tests-by-the-functions-they-reach`.

## From [`gates.md`](gates.md)

### A step's peak (`verification/FR-905`)

MEASURED 2026-11-17: 21 MB in each of 3 runs. Record: `2026.md`.

## From the commit gate (`testing/FR-1033`)

### What stays in front of a commit

MEASURED 2026-11-05: 30 to 37 s a hook. Record: `2026.md`.

### The formatting hook (`verification/FR-1101`, "Commit" in [`gates.md`](gates.md))

MEASURED 2026-11-15: 1.83 s a file. Record: `2026.md`.

## From the change brief (`testing/FR-1036`)

MEASURED 2026-11-06: 0.5 to 17 KB a change. Record: `2026.md`.

## From the coding loop design (`run-a-change-through-a-coding-loop`)

### Fresh-session ramp-up ("why batch tasks")

MEASURED 2026-11-06: 11 minutes to an edit. Record: `2026.md`.

### The agent CLI's real turns (task 2.7)

MEASURED 2026-11-06: `record.sh` 33 s. Record: `2026.md`.
