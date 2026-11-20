## REMOVED Requirements

### Requirement: `coding-loop/FR-128` - one command installs the shipped skills for Claude Code and Cursor

**Reason**: It moves to the `skill-install` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-128` is held by `openspec/specs/skill-install/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-129` - the install never overwrites a file it did not write

**Reason**: It moves to the `skill-install` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-129` is held by `openspec/specs/skill-install/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-130` - `--check` reports drift and `--uninstall` removes only the command's own files

**Reason**: It moves to the `skill-install` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-130` is held by `openspec/specs/skill-install/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-131` - the install registers the loop's MCP server for each agent once the loop exists

**Reason**: It moves to the `skill-install` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-131` is held by `openspec/specs/skill-install/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-380` - a product declares which shipped skills its loop sessions get

**Reason**: It moves to the `skill-install` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-380` is held by `openspec/specs/skill-install/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-383` - an operator installs the remaining skills as local-only files

**Reason**: It moves to the `skill-install` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-383` is held by `openspec/specs/skill-install/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-398` - the staging deploy builds and installs a release

**Reason**: It moves to the `staging-deploy` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-398` is held by `openspec/specs/staging-deploy/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-399` - a failed build or install holds staging without a rollback

**Reason**: It moves to the `staging-deploy` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-399` is held by `openspec/specs/staging-deploy/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-400` - the release setting refuses what cannot deploy

**Reason**: It moves to the `staging-deploy` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-400` is held by `openspec/specs/staging-deploy/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-320` - the staging gate prepares its scratch worktree and records no verdict for a run that graded nothing

**Reason**: It moves to the `staging-deploy` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-320` is held by `openspec/specs/staging-deploy/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-309` - the staging deploy runs the product's command

**Reason**: It moves to the `staging-deploy` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-309` is held by `openspec/specs/staging-deploy/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-045` - the loop deploys a stable base to staging

**Reason**: It moves to the `staging-deploy` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-045` is held by `openspec/specs/staging-deploy/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-046` - a failed staging deploy rolls back and holds deploys

**Reason**: It moves to the `staging-deploy` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-046` is held by `openspec/specs/staging-deploy/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-238` - status shows a red main when the mirror records one

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-238` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-266` - landing rehearses every change whose rehearsal is missing or stale

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-266` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-255` — landing fetches deps after a merge that changed a lock

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-255` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-274` - a base red past a threshold opens an item

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-274` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-256` — one command lands branches and pushes the green tree

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-256` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-258` — one table shows the lane worktrees

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-258` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-288` - the finish rehearses once per tree

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-288` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-290` - a loop diffs against the commit its worktree was cut from

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-290` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-268` - a local base follows its upstream

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-268` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-360` - the rehearsal step's scope comes from its arguments

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-360` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-252` - the finish rehearses a loop change itself

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-252` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-386` - the preflight extract resolves links that point inside the repository

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-386` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-315` - the preflight validates the change at the commit the run starts from

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-315` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-318` - a diverged local base is one inbox item

**Reason**: It moves to the `landing` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-318` is held by `openspec/specs/landing/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-033` — each coder session starts fresh from a handoff the loop builds

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-033` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-034` — `status` says what each closed task and each session cost and whether the loop's steps pay

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-034` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-051` — the runner batches tasks that share a blast radius into one coder session

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-051` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-052` — a session holds at most its budget and rotates at a task boundary

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-052` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-242` - a partial note below the soft share is a stop, not an overflow

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-242` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-244` - status shows a session's start context apart from its re-read tokens, and a turn's output from its result

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-244` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-245` - one command turns a recorded coder turn into a replay fixture

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-245` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-254` - the runner can rotate the batch size between coder sessions

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-254` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-347` - a task joins a batch by its affinity to it

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-347` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-349` - changes share a line by the affinity of their app sets

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-349` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-350` - the arm compares the affinity rule with the overlap rule, and `status` says when to go back

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-350` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-281` - a plan run that did not land runs once per change text

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-281` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-283` - an answer to an overflow starts a new session

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-283` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-287` - a restarted unit resumes the task's session

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-287` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-289` - a task whose check already passes is told so

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-289` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-279` - a session's prompt stays inside its budget

**Reason**: It moves to the `coder-sessions` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-279` is held by `openspec/specs/coder-sessions/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-234` - a blocked task parks with its blocker

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-234` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-235` - the loop skips the tasks it cannot do

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-235` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-250` - an undelivered answer waits

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-250` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-248` - an ask the picker now skips is withdrawn

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-248` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-272` - a loop idle with work opens one stall item and says so once

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-272` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-273` - a failed loop unit is released, retried, then parked with its log tail

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-273` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-275` - `metrics` prints the loop's autonomy per day

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-275` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-286` - runs waiting on the same ask alert once

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-286` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-280` - the watch plans a change once while its plan run waits on an answer

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-280` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-516` - the steward's hold and digest belong to the repository, not to a checkout's path

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-516` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-517` - a paused steward's unit does not start

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-517` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-312` - the watch backs off an identical refusal

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-312` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-314` - `metrics` counts refused starts and crashed loops

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-314` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-316` - a plan run never lowers a status and never plans work already planned

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-316` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-317` - plan output reaches the base only through the landing

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-317` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-319` - the watch reads a product's loop settings only with the code of the same commit

**Reason**: It moves to the `loop-watch` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-319` is held by `openspec/specs/loop-watch/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-263` - a gate run keeps its whole output in a file outside the worktree

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-263` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-264` - a message that cites a failed gate names its log and, without a finding, shows the output's tail

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-264` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-265` - each gate run is one run event

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-265` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-259` - a loop session loads no MCP server

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-259` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-321` - the turn limit follows memory and counts the whole host

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-321` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-322` - a killed unit is recorded

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-322` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-387` - a loop process holds the few loop-database connections its role needs

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-387` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-388` - a loop process names itself to the database

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-388` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-374` - gc and the orphan rule keep a parked run's worktree

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-374` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-375` - an answer re-creates a missing worktree

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-375` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-381` - a run whose process is gone does not stay running

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-381` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-382` - the answer's turn resolves a base conflict

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-382` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-475` - stopping a loop unit ends every process its turns started as a pool user

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-475` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-412` - a new turn waits while the machine's load is over a bound

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-412` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `coding-loop/FR-413` - a running proof lowers the bound for new turns

**Reason**: It moves to the `loop-resources` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `coding-loop/FR-413` is held by `openspec/specs/loop-resources/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

