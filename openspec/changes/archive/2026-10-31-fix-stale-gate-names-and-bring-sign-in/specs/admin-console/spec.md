## MODIFIED Requirements

### Requirement: `admin-console/FR-024` — the admin shows every effective value and where it came from

The admin SHALL show a matrix of the effective profile:

- **Rows:** one per subject (each role, each pass, the lanes and each lane
  method).
- **Columns:** one per plan, and per tenant for the tenants that have a
  layer.

Each cell SHALL show the resolved tier, model, effort ladder, turns and tools.
It SHALL also name the layer that set each value, or the cap that clamped it.
The matrix is computed by the same resolver as a launch (`agents/FR-275`), so
it cannot show a value a launch would not use.

A run's page SHALL offer "explain" for each stage, as a column added to the
stage's panel (`admin-console/FR-032`). It shows that stage's recorded
provenance (`agents/FR-277`) beside what the same subject would resolve to
now. `mix lagrange.config.resolve <subject> --tenant <id>` SHALL print
the same explanation.

#### Scenario: a tenant's cell names its override {#admin-console/FR-024/S1}

- **WHEN** a tenant has a layer setting the coder's tier
- **THEN** that tenant's coder cell shows the tier, and names the tenant layer
  and its version as the source

#### Scenario: a stage explains itself after a change {#admin-console/FR-024/S2}

- **WHEN** an operator explains a stage that ran before the coder's layer was
  changed
- **THEN** the page shows the settings the stage ran with and their sources,
  beside what the coder resolves to now

### Requirement: `admin-console/FR-029` — an operator who configures agents previews, compares and publishes a prompt version

The admin SHALL show a prompt page for each subject: a role, with its
identity and one tab per call, a lane method, a shared partial, or any
other subject of `agents/FR-294`. It lists the subject's versions with their
author, note and time, and which scopes' profiles use each one
(`agents/FR-280`).

A draft SHALL be editable only for layers 1 to 3. The slots of layers 4 to 8
are shown in place, locked, and labelled by owner: platform, role, run or
person. The locked text of `agents/FR-294`, the boundary note and the reply's
keys, SHALL be shown read-only in the preview.

The page SHALL offer:

- **preview:** the full prompt rendered against a recorded stage chosen by the
  operator, with an estimated token count per layer;
- **diff:** the draft against the shipped version and against any published
  version;
- **publish:** with a required note, under the permission and audit of
  `admin-console/FR-023`.

A publish does not change what any stage uses until a profile layer names the
version.

The preview SHALL show the person's words only to operators allowed to read
that tenant, and record opening them as a tenant read (`operators/FR-004`).

A product's task over `Lagrange.Engine.Prompt.Preview` (Axonn's
`mix axonn.prompt.render SUBJECT --stage ID [--version N]`) SHALL print the
same preview. `mix lagrange.config.export | import` SHALL carry the registry too, as
one file per subject beside the profile layers. An import is validated and
published like the page's publish, and prompts are imported before layers.

#### Scenario: preview against a recorded stage {#admin-console/FR-029/S1}

- **WHEN** an operator previews the plan call of a coder draft against a
  recorded coder stage
- **THEN** they see all eight layers, with the stage's own objective and plan
  in the slots and an estimated token count for each layer

#### Scenario: publishing changes nothing by itself {#admin-console/FR-029/S2}

- **WHEN** an operator publishes coder version 4 and no profile names it
- **THEN** the next coder stage is sent the version it was sent before

### Requirement: `admin-console/FR-031` — operators run replays and judge pairs

The admin SHALL let an operator who configures agents:

- keep golden sets of house-tenant runs and written instructions;
- prepare a replay of an experiment over a golden set, which shows its
  estimated cost;
- start the replay only by confirming that cost.

The replay page SHALL show its pairs as they finish, side by side, with each
run's figures and links to both runs. For each pair, any operator may record
a preference. The page totals the preferences and figures per arm.

The system map (`admin-console/FR-025`) SHALL show, for each route, its last
7 days' run count and who decided it, split by decider.

A product's task over `Lagrange.Engine.Evals.Replays.Command` (Axonn's
`mix axonn.experiment.replay EXPERIMENT --set GOLDEN`) SHALL prepare a replay
and print its estimate, and start it only with `--confirm`.

#### Scenario: a replay shows its cost first {#admin-console/FR-031/S1}

- **WHEN** an operator prepares a replay of 12 items whose routes' median run
  costs $0.80
- **THEN** the page shows an estimate of $19.20 for 24 runs, and nothing
  starts until they confirm

#### Scenario: preferences total per arm {#admin-console/FR-031/S2}

- **WHEN** an operator has recorded 7 `b`, 3 `a` and 2 `same` across 12 pairs
- **THEN** the replay shows arm b preferred 7 to 3, with 2 the same
