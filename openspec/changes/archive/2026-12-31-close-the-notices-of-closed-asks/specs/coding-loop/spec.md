## MODIFIED Requirements

### Requirement: `coding-loop/FR-12431` - an item whose condition is over closes at the next tick

At each tick the watch SHALL close, in one update per class and with `closed_as` `cleared`, every undecided item whose
condition is over, whoever it is addressed to: a refusal by a usage limit whose reset time passed, a `raised` item no
run waits on, an alert on a unit or scope the host no longer has, and an ask whose run ended or is gone, whatever
checkout or host it was raised in. The failed `session-N.scope` units of one scope SHALL be one family and one alert.
A `failed`, `harness:delivery:` or `harness:finish:` item SHALL close when its change had a run that started, an answer
or a landing after the item was last raised, or is archived. The notice that an ask was closed
with its ended run SHALL close when the change had such a run, answer or landing after the ask was raised, when the
change is archived, or when the reset time of the usage limit the ask names passed. A `lane_land`, `lane_failed`,
`lane_cut` or `handback` item SHALL NOT close by this rule. An item somebody decided SHALL stay as it is.

#### Scenario: a limit that reset {#coding-loop/FR-12431/S1}
- **GIVEN** a `raised` item for the person on a limit refusal whose reset time passed, one whose reset is in an hour, and one the person decided
- **WHEN** the watch ticks
- **THEN** only the first closes, as `cleared`

#### Scenario: a scope and a checkout that are gone {#coding-loop/FR-12431/S2}
- **GIVEN** an alert on the failed `session-12.scope`, one on the `session` family the host still lists, and an ask item of a checkout this host lacks whose run is abandoned
- **WHEN** the watch ticks
- **THEN** the alert on the one session and the ask item are closed, and the family alert stays

#### Scenario: a failure and a harness alert end with their change {#coding-loop/FR-12431/S3}
- **GIVEN** a `failed`, a `harness:delivery:` and a `harness:finish:` item of each of two changes and a `lane_failed` item of the first
- **WHEN** the first change is run again and the inbox is cleared
- **THEN** its three items close, while the `lane_failed` item, the other change's items and an item raised after the run stay

#### Scenario: the notice of a closed ask {#coding-loop/FR-12431/S4}
- **GIVEN** notices that the asks of six ended runs were closed: the change of one was run again after the ask, of one answered, of one archived, one ask names a limit that reset and one a limit that did not, and the last change did not move on
- **WHEN** the inbox is cleared
- **THEN** the first four notices close, as `cleared`, and the last two stay
