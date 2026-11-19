## ADDED Requirements

### Requirement: `platform/FR-311` — a drawn form binds to an operation on request

`mix lagrange_gen.bind.operation OPERATION --template PATH [--form N]` SHALL bind the named form of a drawn template to an existing operation. It SHALL change only the form's submit target, the names of the inputs it matches to the operation's fields, and a hidden row-id input when an update or a delete needs one. It SHALL add the place where the refusal sentences show. Every other byte of the template SHALL stay as it was. An input or field it cannot match SHALL be reported with its line and left in place. It SHALL write the operation's test (`lagrange_gen.gen.operation`'s test) against the drawn page. A template with several forms and no `--form` SHALL bind nothing and list the forms with their lines.

#### Scenario: a drawn task form submits the operation {#platform/FR-311/S1}

- **WHEN** a drawn template has one form with a "Title" input, and `bind.operation create_task --template PATH` runs
- **THEN** the form submits `create_task`, its input is named after the operation's `title` field, and the operation's test passes against the page

#### Scenario: nothing else in the template changes {#platform/FR-311/S2}

- **WHEN** the bind runs on a template with classes, tabs and copy around the form
- **THEN** every byte outside the form's opening tag, its inputs' names and the added hidden input and error place is unchanged

#### Scenario: an unmatched input is reported, not removed {#platform/FR-311/S3}

- **WHEN** the drawn form has an input "Colour" that no field of the operation matches
- **THEN** the input stays, and the bind reports it with its line

### Requirement: `platform/FR-312` — a drawn sign-in or sign-up page binds to the accounts

`mix lagrange_gen.bind.accounts --template PATH` SHALL bind each form of the template that holds an email and a password input: a form with nothing else required to `/sign-in`, and a form with more fields or a password confirmation to `/sign-up`. Each extra field SHALL be accepted by the register action, and SHALL be added to the user resource with its migration when the resource lacks it. The accounts' refusal messages SHALL show in the form's error place. Tabs, layout and copy SHALL stay as drawn.

#### Scenario: drawn tabs bind both forms {#platform/FR-312/S1}

- **WHEN** a drawn sign-in page has a sign-in tab with email and password inputs, and a sign-up tab that adds "Name"
- **THEN** the first form posts to `/sign-in`, the second to `/sign-up`, and a person can sign up with a name and then sign in

#### Scenario: a wrong password shows on the drawn page {#platform/FR-312/S2}

- **WHEN** a person signs in with a wrong password on the bound page
- **THEN** the drawn page shows the accounts' refusal, with the email kept

### Requirement: `platform/FR-313` — a probe finding says its rule and its fix

Each finding of the probe that runs inside a generated application SHALL carry a stable rule id and a one-line fix. `lagrange_app`'s usage rules SHALL list every rule with its fix, together with the helpers that a generated application's acceptance tests use. A rule with no row in the usage rules SHALL fail `lagrange_app`'s suite.

Evidence: Axonn run `01a1eeea`, 2026-11-19. The coder read the probe's source in five slices and the test library's source to learn why a finding fired.

#### Scenario: a finding names its rule and fix {#platform/FR-313/S1}

- **WHEN** the probe finds a form whose input is named `id`
- **THEN** the finding carries its rule id and a fix line naming the input to rename

#### Scenario: every rule is documented {#platform/FR-313/S2}

- **WHEN** a rule is added to the probe without a row in the usage rules
- **THEN** `lagrange_app`'s suite fails, naming the rule
