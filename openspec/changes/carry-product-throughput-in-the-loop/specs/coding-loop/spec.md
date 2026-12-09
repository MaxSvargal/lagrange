## ADDED Requirements

### Requirement: `coding-loop/FR-2233` - a withdraw builds the roadmap at most once

The withdraw of `coding-loop/FR-248` SHALL read every waiting run's task against one roadmap of the tree: the watch tick's when the tick gives it, else one built for the whole withdraw. It SHALL NOT build a roadmap for each waiting run.

#### Scenario: the withdraw reads the roadmap it is given {#coding-loop/FR-2233/S1}
- **GIVEN** change `c` with tasks 1.1 and 1.2, each with a waiting run, and no dependency in the tree
- **WHEN** the withdraw runs alone, then with a roadmap whose row for `c` holds 1.1 on `x`, which has not landed
- **THEN** the first withdraws nothing, and the second withdraws 1.1 alone with `withdrawn: held by its dependency x, which has not landed`

### Requirement: `coding-loop/FR-2234` - a wait line spells each change's own wait once

The waiting line of `coding-loop/FR-271` SHALL spell the chain of a change it waits on at that change's first mention in the line. A later mention in the same line SHALL name the change, with what the dependent cites of it, and SHALL NOT spell its chain again. A dependency that is a draft, whose loop ended, or whose run waits or holds SHALL keep that one clause at every mention.

#### Scenario: a lattice of shared dependencies {#coding-loop/FR-2234/S1}
- **GIVEN** draft `a`, approved `x1` and `y1` depending on `a`, approved `xN` and `yN` depending on `x(N-1)` and `y(N-1)` up to 8, and approved `z` depending on `x8` and `y8`
- **WHEN** the watch ticks
- **THEN** `z`'s line holds `xN, which waits on` and `yN, which waits on` once each, names `a, a draft`, and is under 2,000 bytes

### Requirement: `coding-loop/FR-2235` - a held run names its hold

When a blocked note holds a change's waiting run (`coding-loop/FR-779`) and its newest loop ended with open tasks (`coding-loop/FR-1945`), the watch SHALL give the change the line `its run R holds on HOLD, which lifts by itself`. Each dependent's chain SHALL read `whose run R holds on HOLD`, with no ask. When a run of the change waits on an ask, the line SHALL name that ask. A waiting run with no ask and no hold SHALL keep the line of `coding-loop/FR-2105`.

#### Scenario: a held run's change and its dependent {#coding-loop/FR-2235/S1}
- **GIVEN** approved `c` whose newest loop ended waiting, with run R of task 1.1 held on `change:x`, and approved `d` depending on `c`
- **WHEN** the watch ticks after main moved
- **THEN** `c` waits with `its run R holds on change:x, which lifts by itself`, and `d`'s line names `c, whose run R holds on change:x` and no ask
