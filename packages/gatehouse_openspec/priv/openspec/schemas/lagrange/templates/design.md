## Context

<!-- Current state and constraints that shape the approach. See proposal.md for motivation - don't restate it -->

## Goals / Non-Goals

**Goals:**
<!-- What this design aims to achieve -->

**Non-Goals:**
<!-- What is explicitly out of scope -->

## Decisions

<!-- Key design decisions with rationale and alternatives considered -->

## Risks / Trade-offs

<!-- Known risks and trade-offs -->

## Forward review

### Related changes

<!-- Run `mix gatehouse.openspec.related "<topic words>"`; name each hit this change extends, supersedes or depends on, or say why none applies -->

### Options

<!-- Open with `One-way door: <what is hard to undo>` (a public interface, stored data or schema, host topology, a security boundary, a hot loop) or `Two-way door: <why it is cheap to undo>`; a two-way door stops there. A one-way door lists its criteria in order, then 2 or 3 options from different angles, one of them reuse or extension of what exists by name, as a table of option, cost now, cost at 10x, risk, lines; the choice is its own row; end with `Switch if: <measurement or event>` -->

### Load and time budget

<!-- What it costs at the size it runs at, in seconds, CPU or bytes, with a MEASURED baseline for a hot path -->

### Complexity

<!-- Big-O in the size that grows, and today's size -->

### Resource bounds

<!-- Processes, memory, files, connections it starts, and what bounds each; what a crash leaves behind -->

### Recursion and re-entry

<!-- What happens when it calls itself, or a hook, gate or commit it triggers runs it again -->

### Failure and degraded mode

<!-- What fails, how the user sees it, and what still works -->

### Security and tenancy

<!-- Secrets, tenant isolation, trust boundaries; `n/a: <reason>` if none -->

### Public interface

<!-- What a consumer reads or calls that is new or changed, and what stays compatible -->

### Observability

<!-- The number or signal that shows it working, and the alarm when it is not -->

### Second and third step

<!-- What this enables next, and what changes at 10x size -->

### Grounding

<!-- Optional: the code, measurement or source each claim above rests on -->
