Recommended: none
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Archive the change, then apply `ed -s openspec/changes/archive/2026-10-29-declare-deliverables-with-spark/specs/agents/spec.md < patches/archived-agents-spec.ed` (path of this change after its own archive), and run `check/back-translate.pl` on the result against `git show HEAD:<that file>`: identical. Oracle: `git diff --stat` on the archived record shows two lines changed.

Task 2.1 of tasks.md.
