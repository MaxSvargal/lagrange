# Design: drop-the-hosting-specs-dead-evidence-links

## Context

An `Evidence:` line points a requirement at the archived delta that holds its incident. Seven of them came with the text of `freeze-the-platform-foundations` and point at archives of Axonn, where the requirements were first written.

## Decisions

The lines go; the archived delta of `freeze-the-platform-foundations` keeps them, so the names of the Axonn changes stay readable there. Copying Axonn's archives here would bring product history into the framework.

## Forward review

### Related changes

It follows `freeze-the-platform-foundations`, which brought the lines. No open change edits these lines; `serve-the-proven-version-while-a-merge-is-open` and the other open deltas of `hosting` modify other requirements or replace a whole block when they archive.

### Options

Two-way door: a later change can add an `Evidence:` line back once its archive is in this repository.

### Load and time budget

None: text only.

### Complexity

None: seven lines of one file.

### Resource bounds

None: nothing starts.

### Recursion and re-entry

None: no hook or gate reads the lines except the evidence check.

### Failure and degraded mode

If a link is dropped by mistake, a reader loses a pointer to history; the obligation stays in the requirement.

### Security and tenancy

n/a: no code, secret or tenant data is touched.

### Public interface

Unchanged.

### Observability

The evidence step of `mix openspec.check` reports no finding for `openspec/specs/hosting/spec.md`.

### Second and third step

None planned.
