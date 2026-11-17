## ADDED Requirements

### Requirement: `model-access/FR-077` — a plan's cap may grant fast output

A plan cap SHALL carry `fast_output`, false unless set, and the shipped
caps SHALL grant it to `enterprise` only. A launch whose cap grants it
SHALL ask for fast output when its model offers it on the Anthropic API:
the delegated CLI through its `fastMode` setting, the API backend through
`"speed": "fast"`, priced at the model's fast rates. A launch whose cap
does not grant it, or whose model or provider does not offer it, SHALL
launch as before, and its recorded values SHALL NOT change.

#### Scenario: only enterprise is granted {#model-access/FR-077/S1}
- **WHEN** the shipped caps are read
- **THEN** `enterprise` grants fast output and `free`, `pro` and `business` do not

#### Scenario: a granted CLI launch of Opus 5.5 sets fast mode {#model-access/FR-077/S2}
- **GIVEN** a launch with `fast: true`
- **WHEN** its model is `claude-opus-5-5` on the Anthropic API
- **THEN** its argv carries `--settings {"fastMode":true}`, and on Sonnet 5.5, on Bedrock or without `fast: true` it does not

#### Scenario: a granted API call asks for speed fast {#model-access/FR-077/S3}
- **GIVEN** an API-backend launch with `fast: true`
- **WHEN** it calls `claude-opus-5-5` and then `claude-sonnet-5-5`
- **THEN** the first request carries `"speed": "fast"` and is priced at $8 and $40 per million input and output tokens, and the second carries no `speed`

#### Scenario: the grant reaches the launch {#model-access/FR-077/S4}
- **GIVEN** a coder whose plan's cap grants fast output
- **WHEN** its launch options and recorded values are read
- **THEN** they carry `fast: true` and `"fast_output": true`, and a cap without the grant, or no cap, carries neither

### Requirement: `agents/FR-549` — a ladder rung may name the model its attempt runs on

A rung of a profile's ladder MAY name a `model` the model catalog holds,
and a profile naming another SHALL be refused. The attempt that takes
the rung SHALL launch on that model, on the provider and backend of its
tier's binding, at the rung's effort, unless the provider does not carry
the model or only tiers above the plan cap's `max_tier` bind it; then the
tier's model SHALL stand.

#### Scenario: an arm runs coder repairs on Sonnet 5.5 at low effort {#agents/FR-549/S1}
- **GIVEN** `balanced` and `reasoning` bound to one model, as production binds Opus 5.5, and an arm's coder layer with the ladder `medium`, then `low` on a catalogued model no tier binds, as Sonnet 5.5
- **WHEN** the coder resolves on that arm at attempts 1, 2 and 3, and on another arm at attempt 2
- **THEN** attempt 1 runs the tier's model at medium, attempts 2 and 3 run the rung's model at low on the tier's provider, and the other arm runs the tier's model

#### Scenario: a rung cannot climb past the cap {#agents/FR-549/S2}
- **GIVEN** a free cap with `max_tier: balanced`, `balanced` bound to one model and `reasoning` to another
- **WHEN** a rung names the model `reasoning` binds
- **THEN** the attempt runs the model `balanced` binds

#### Scenario: an unknown model is refused {#agents/FR-549/S3}
- **WHEN** a layer's rung names a model the catalog does not hold
- **THEN** the layer is refused, naming the model, and a rung naming a catalogued model is accepted

### Requirement: `agents/FR-550` — a build role may spawn the harness's own sub-agents by default

The shipped profile of every role that works in the run's workspace SHALL
list the harness's sub-agent tool, `Agent`, among its built-in tools, and
the catalog's built-in tools a profile may name SHALL hold `Agent` beside
its older name `Task`. A layer that sets the role's `tools` replaces the
list as before, so an operator can take `Agent` out again.

#### Scenario: a workspace role's shipped tools hold Agent {#agents/FR-550/S1}
- **GIVEN** a pipeline whose `coder` stage works in the run's workspace and whose `prepare` stage does not
- **WHEN** the shipped profiles of both are read
- **THEN** the coder's built-in tools hold `Agent` and not `Task`, and `prepare` keeps `default`

#### Scenario: the catalog names Agent and a launch passes it {#agents/FR-550/S2}
- **WHEN** the catalog's built-in tools are read and a launch names `Read` and `Agent`
- **THEN** the catalog holds `Agent` and `Task`, and the launch's `--tools` is `Read,Agent`
