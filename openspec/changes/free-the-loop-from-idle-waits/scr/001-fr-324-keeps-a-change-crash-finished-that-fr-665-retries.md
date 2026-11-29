# SCR-001: `coding-loop/FR-324` keeps a change-class crash finished for good, which `coding-loop/FR-665` retries

Status: accepted

Recommended: accept; FR-324 says a change-class crash is started again only as FR-665 retries a failed change or when `resume --change` hands it back, and S2's THEN reads the retry wait line.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-324/S2` against `coding-loop/FR-665`
Iterations affected: task 5.1 of this change (`fb267eb23`)
Cost to date on this criterion: none beyond task 5.1; its test already asserts the FR-665 line

## Current text

> `coding-loop/FR-324` (`openspec/changes/fix-five-loop-gaps-found-on-1120/specs/coding-loop/spec.md:129-131`): "A crash of class `change` SHALL end the loop `failed` and the change SHALL stay finished for the watch until `resume --change` hands it back (`coding-loop/FR-609`)."

> `coding-loop/FR-324/S2` (same file, `:138-141`): "**THEN** the class is `change`, the loop is `failed`, and the next tick says the watch does not start the change again"

> `coding-loop/FR-665` (`openspec/changes/free-the-loop-from-idle-waits/specs/loop-watch/spec.md:5`): "When the newest code loop of an approved change ended `failed`, and was neither refused, orphaned, stopped nor a platform crash, the watch SHALL start the change again ... at most `failed_retries:` (default 1) times in a row ... Until a retry is due the change's wait line SHALL name when it retries."

## Why the loop cannot satisfy it

A change-class crash ends the loop `failed` with a `crashed` event of
class `change`. It is not refused, orphaned, stopped or a platform crash,
so FR-665 applies: the watch starts the change again once the base moves
past the loop's commit or `failed_retry_hours:` pass, and until then the
wait line names when it retries
(`packages/lagrange_loop/lib/lagrange/loop/failures.ex:136`). FR-324
says the same change stays finished until a person runs `resume
--change`, and S2 says the next tick reports that the watch will not
start it again. Both cannot hold for the same loop.

Task 5.1 followed FR-665, the newer approved requirement: the S2 test
now asserts `ended failed at` and `retries when main moves past`
(`packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs:62-65`).
The first half of S2 (class `change`, loop `failed`, nothing started on
that tick) still holds as written; only the clause "does not start the
change again" disagrees.

## Fault layer

Spec

Two approved requirements disagree in their text. The code and the test
follow FR-665.

## Proposed replacement

> `coding-loop/FR-324`, last sentence: "A crash of class `change` SHALL end the loop `failed`; the watch SHALL start the change again only as `coding-loop/FR-665` retries a failed change, or once `resume --change` hands it back (`coding-loop/FR-609`)."

> `coding-loop/FR-324/S2`: "**THEN** the class is `change`, the loop is `failed`, and the next tick starts nothing and its wait line names when the change retries (`coding-loop/FR-665`)"

FR-324 is not in `openspec/specs/` yet; its newest text is the MODIFIED
requirement of `fix-five-loop-gaps-found-on-1120`. The replacement rides
this change's delta as a MODIFIED `coding-loop/FR-324` in
`specs/coding-loop/spec.md`, archived after that change.

## Behavior change?

**NO**

Measured against the approved specs at this head, the behavior is FR-665's: a
change-class crash is retried at most `failed_retries:` times, then one
`failed:CHANGE:LOOP` person item is opened. The code at `40b5ca9e7` does
that, and the S2 test asserts it. The replacement only removes the FR-324
clause that FR-665 already overrides. `resume --change` keeps its
meaning: it hands a change back sooner than the retry would.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml (this change: `coding-loop/FR-324/S2` with test `test/lagrange/loop/platform_crash_test.exs`, app `lagrange_loop`)
- [x] specs/coding-loop/spec.md (this change: MODIFIED `coding-loop/FR-324` with the replacement)
- [x] tasks.md (none; task 5.1 already moved the S2 assertion)
- [x] tests for `coding-loop/FR-324/S2` (none; `platform_crash_test.exs:51-67` already asserts the replacement)

## Alternatives considered

- Exempt change-class crashes from FR-665, so a crash on merits stays
  finished as FR-324 says. Rejected: a crash on merits is a failed run
  like any other, and the idle hours this change removes include changes
  that crashed once on a flaky step and sat until a person ran `resume
  --change`. It would also need code and a test that undo task 5.1.
- Leave the texts as they are and let the test name FR-665 in a comment,
  as it does now. Rejected: `openspec.check` and readers of FR-324 keep
  reading a promise the watch does not keep.

## Decision

By: person (orchestrator, standing permission items 1 and 13)
Date: 2026-11-21
Rationale: Behaviour change NO, blast radius contained. The watch code and platform_crash_test already follow FR-665; FR-324 and its S2 now say the same, in this change's MODIFIED delta.
