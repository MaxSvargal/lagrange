## ADDED Requirements

### Requirement: `coding-loop/FR-1991` - a loop-state commit reaches trunk on its parent's pass

When the pre-push hook checks a push to trunk whose head has no recorded
`prepush` pass, it SHALL accept the head when its first parent is the
remote trunk's current tip, the push moves trunk by that one commit, and the
head's tree differs from the parent's tree only as `coding-loop/FR-791`
defines a loop-state tree: `openspec/changes/<change>/.openspec.yaml` files
of open changes, and in each only the keys `priority`, `hold` and `hold_by`,
every other key unchanged and the file parsing through the dialect. It SHALL
print one line `pre-push: loop state only (priority of CHANGE); trunk tip
TIP passed the gate` and let the push go on. A push of more than one commit,
a head whose first parent is not the remote tip, and any other difference
SHALL need the recorded pass as today.

#### Scenario: a priority commit on the trunk tip is pushed {#coding-loop/FR-1991/S1}
- **GIVEN** a product whose remote trunk tip T is pushed, and a commit P on T that changes only C's `priority:`
- **WHEN** `git push origin P:main` runs the pre-push hook with no prepush pass recorded on P
- **THEN** the push is accepted and the hook prints `loop state only (priority of C)`

#### Scenario: another file needs the pass {#coding-loop/FR-1991/S2}
- **GIVEN** the product of S1 and a commit on T that changes C's `priority:` and one line of `lib/a.ex`
- **WHEN** it is pushed to trunk with no recorded pass
- **THEN** the push is refused naming `mix prepush`

#### Scenario: a commit not on the remote tip needs the pass {#coding-loop/FR-1991/S3}
- **GIVEN** the product of S1 and a priority-only commit whose parent is a commit above T that the remote lacks
- **WHEN** both are pushed to trunk with no recorded pass
- **THEN** the push is refused naming `mix prepush`

#### Scenario: another key of the metadata needs the pass {#coding-loop/FR-1991/S4}
- **GIVEN** the product of S1 and a commit on T that changes C's `priority:` and its `status:`
- **WHEN** it is pushed to trunk with no recorded pass
- **THEN** the push is refused naming `mix prepush`
