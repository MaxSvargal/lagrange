## ADDED Requirements

### Requirement: `coding-loop/FR-670` - a unit loop whose wait ran out exits 75 and is no crash

When a loop that its unit runs (`coding-loop/FR-262`) ends with the exit
`{:shutdown, 75}` of a wait that ran out (`coding-loop/FR-012`), the watch
SHALL record no `crashed` event and set no outcome for the loop, and the
loop's process SHALL exit with status 75 so its unit starts it again from
its branch. Every other exit or error of the run SHALL stay a crash with
its class (`coding-loop/FR-324`), and the loop SHALL end failed.

#### Scenario: a wait that ran out ends the unit with 75 {#coding-loop/FR-670/S1}
- **GIVEN** a started loop of change `c` run as its unit runs it, whose run exits `{:shutdown, 75}`
- **WHEN** the run ends
- **THEN** the process exits `{:shutdown, 75}`, the loop has no `crashed` event and no outcome

#### Scenario: any other exit is still a crash {#coding-loop/FR-670/S2}
- **GIVEN** the same loop, whose run exits `{:shutdown, 1}`
- **WHEN** the run ends
- **THEN** the loop has one `crashed` event of class `change` and its outcome is `failed`
