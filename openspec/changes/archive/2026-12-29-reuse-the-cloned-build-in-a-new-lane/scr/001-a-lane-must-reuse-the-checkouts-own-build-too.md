# SCR-001: testing/FR-9176 leaves a product's own code to compile whole in every lane

Status: accepted

Recommended: accept; the hotfix lgbuild-1219 (owner, 2026-12-19) already ships the proposed behaviour.

## Trigger

Signature: contradiction
Criterion: `testing/FR-9176`
Iterations affected: 1 (lane/lgbuild-1219)
Cost to date on this criterion: 22 min of compile per RESHER lane, nine lanes waiting hours on 2026-12-19

## Current text

> A manifest of the checkout's own code SHALL be left as it is, so that code compiles again in the lane: its modules hold the absolute directory they were compiled in.

## Why the loop cannot satisfy it

The owner's task for lgbuild-1219 asks that the first compile in a new lane compile only what differs from the seed's commit. Leaving the product's own manifest as it is makes Mix compile the product whole: its manifest records the directory it was compiled in, and the compile-time config it recorded names that directory. MEASURED 2026-12-19 on 178 (load 75 to 125): a RESHER lane cloned with the current text compiled 3805 files and was still compiling at 590 s; with the proposed text, cloned from a current seed, `mix compile` took 45 s and compiled no file. A seed that was itself copied from another checkout (`/home/gate/manual/rs-seed`, then `rs21-1219`) records the earlier directory, so the rewrite must take the directories from the manifests, not only from the source checkout.

## Proposed text

> When `mix gatehouse.lane.new` clones a checkout's `_build/` into a lane (`testing/FR-1109`), each cloned Elixir compile manifest SHALL name the lane's directories wherever it names the checkout's, or the directory the checkout's own project or a dependency under its `deps/` was compiled in, with the manifest's modification time kept. A source that read a compile-time config value naming such a directory SHALL be compiled again in the lane, and when the lane's config files and `mix.lock` equal the checkout's, the manifest SHALL record them as not changed, so that the lane's first `mix compile` compiles only what differs from the checkout and what read its directory.

Scenario S1 becomes: GIVEN a checkout built in test whose compile-time config names its directory and holds a regex, WHEN a lane is made from it (or from a copy of it) and `mix compile` runs there after one source changed, THEN only the changed source's module and the module that read the directory are compiled again, and that module returns the lane's directory.

## Interim

`LaneNew.clone_in/2` implements the proposed text; `lane_new_reuse_build_test.exs` holds both cases under `testing/FR-9176/S1`. A module that reads a checkout path at compile time without `compile_env` (an untracked `Application.get_env` or `__DIR__` read at runtime) keeps the seed's path until its source changes.

## Decision

By: orchestrator as the person (standing grant 12)
Date: 2026-12-29
Rationale: The proposed text is what `LaneNew.clone_in/2` does and what both cases of `lane_new_reuse_build_test.exs` check; the hotfix shipped on the owner's word of 2026-12-19. The delta takes the text over.
