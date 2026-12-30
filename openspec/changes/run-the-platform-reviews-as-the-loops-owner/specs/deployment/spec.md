## ADDED Requirements

### Requirement: `deployment/FR-12265` - the review units run as the loops' owner and log where its group reads

The `loop_host` role SHALL run `lagrange-review-daily.service` and `lagrange-review-weekly.service` as the loops' owner,
from the owner's checkout of the loop repository, with the reports under the owner's `loops/_loop/reviews`. Both units
SHALL append their output to one log file in a directory of mode 2770 whose group is the loop group. The health unit SHALL
name that log as the log of both units and SHALL look for the reports in the same directory.

#### Scenario: the units name the owner, the checkout and the log {#deployment/FR-12265/S1}
- **GIVEN** a loop host whose loops' owner is `dev1`
- **WHEN** the role converges it
- **THEN** both review units hold `User=dev1`, the working directory `/home/dev1/loops/lagrange`, `--dir "/home/dev1/loops/_loop/reviews"` and an append log, and read no steward environment, and the log's directory has mode 2770
