## Context

Seeding is a saving, so nothing a seed runs into should fail a gate. `boundary.packages` and `packages compile alone` both start as soon as `compile` is done, and the second compiles the engine's test build in that package's own `_build`. Reading a build under compilation is the normal case on a cold run.

## Goals / Non-Goals

**Goals:** a seed never fails a step, and never leaves a target it did not finish.

**Non-Goals:** ordering `boundary.packages` after `packages compile alone`. The two side by side keep the gate's cold time down, and a seed that costs a recompile when it loses the race is the cheaper answer.

## Decisions

### D1. The `.app` marks a finished build

`File.dir?(ebin)` is true from a compiler's first module. `ebin/<dep>.app` is the last thing `mix compile.app` and rebar write, so a cold source mid-compile does not count. A source that has lost its `.app` recompiles in the target, which is what a miss costs anyway.

### D2. A copy goes through a rename

The copy goes to `_build/test/.seeding-<os pid>-<dep>`, outside `lib/`, so no Mix loads it, and on the same disk, so the rename is atomic. Any failure, including a target another step made in the meantime, removes the partial and leaves the package to compile its own.

## Risks / Trade-offs

A dependency whose build does not write `ebin/<dep>.app` is never seeded. It compiles once per package, as it did before seeding.
