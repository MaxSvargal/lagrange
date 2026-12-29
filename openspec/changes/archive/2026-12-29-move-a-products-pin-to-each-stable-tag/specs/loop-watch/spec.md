## ADDED Requirements

### Requirement: `coding-loop/FR-653` - the watch moves a product's Lagrange pin to each new stable tag through the product's gates

At each tick, after the staging pass, the watch SHALL read the base head's
`mix.lock`. When it pins `lagrange` by git, the pin's URL holds at least one
tag `stable-*`, the newest such tag by name names a commit other than the
locked one that descends from it, no `all` hold is active, and no
`pin_bump` event of the repository names that tag, the watch SHALL cut the
branch `lagrange-pin/<tag>` from the base head in a worktree, run
`mix lagrange.upgrade <tag> --json` there, and on its exit 0 commit every
change it made with the message it wrote and land the branch through the
repository's land queue, graded by the loop's `finish_gate` and pushed as
the loop's own landings are. A failed upgrade or a landing that does not
land SHALL leave the base and its pin unchanged and open one item addressed
to the orchestrator, keyed `pin-bump:<tag>`, naming the failing step and the
last lines of its output. Each attempt SHALL record one `pin_bump` event
naming the tag and its outcome, so a tag is tried once. A lock that pins no
Lagrange, a URL with no stable tag, and a newest tag that does not descend
from the locked commit SHALL run nothing and record nothing.

#### Scenario: a new stable tag lands one pin commit {#coding-loop/FR-653/S1}
- **GIVEN** a product whose `mix.lock` pins a fixture Lagrange repository at commit A, and that repository's tag `stable-2026-11-20` on commit B, a child of A
- **WHEN** the pin bump ticks twice with an upgrade seam that writes B into `mix.lock` and a commit message, and a passing grade
- **THEN** the base's first-parent history gains one landing whose `mix.lock` pins B, one `pin_bump` event names the tag with outcome `landed`, no `pin-bump:` item is open, and the upgrade seam ran once

#### Scenario: a red upgrade step leaves the pin and opens one item {#coding-loop/FR-653/S2}
- **GIVEN** the product and the tag of S1
- **WHEN** the pin bump ticks twice with an upgrade seam that exits 1 and reports the step `precommit` failed
- **THEN** the base head is unchanged and still pins A, one item keyed `pin-bump:stable-2026-11-20` names `precommit` and the output's last lines, and the upgrade seam ran once

#### Scenario: a red finish gate leaves the pin and opens one item {#coding-loop/FR-653/S3}
- **GIVEN** the product and the tag of S1, and an upgrade seam that succeeds
- **WHEN** the pin bump ticks with a grade whose finding names the step `test`
- **THEN** the base head is unchanged, one item keyed `pin-bump:stable-2026-11-20` names `test`, and the branch `lagrange-pin/stable-2026-11-20` keeps the pin commit

#### Scenario: nothing to move runs nothing {#coding-loop/FR-653/S4}
- **GIVEN** in turn a product whose lock pins no Lagrange, one whose Lagrange holds no stable tag, one whose newest stable tag names the locked commit, and one whose newest stable tag is an ancestor of the locked commit
- **WHEN** the pin bump ticks
- **THEN** the upgrade seam never runs, no `pin_bump` event is recorded and no item is open, and a watch tick of the first returns `:off` for the pin bump
