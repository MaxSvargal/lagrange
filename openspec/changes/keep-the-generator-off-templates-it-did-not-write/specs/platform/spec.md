## ADDED Requirements

### Requirement: `platform/FR-232` - the generator edits no template it did not write

When the generator wires accounts, organizations or roles into an
application, it SHALL edit a template only when the generator wrote it:
a template whose first element carries `data-generated`, and never a
template under `lib/<app>_web/components/design/`. For any other
template it SHALL leave the file unchanged and SHALL report each edit it
would have made, with its path and the line to place. An operation a
role may not run SHALL still be refused on the server.

#### Scenario: a drawn form keeps its markup {#platform/FR-232/S1}
- **GIVEN** an application with organizations, a drawn template `components/design/home.html.heex` with a form for an organization-scoped operation, and a composed page template calling its component
- **WHEN** the accounts wiring is applied
- **THEN** both templates are byte for byte unchanged, and the report names the form's role check and the component's `who` with their paths

#### Scenario: a drawn layout gets no bar {#platform/FR-232/S2}
- **GIVEN** an application whose app layout carries no `data-generated` marker
- **WHEN** the accounts wiring is applied
- **THEN** the layout is unchanged, the account bar component exists, and the report names the one line that places it

#### Scenario: a generated layout still gets the bar {#platform/FR-232/S3}
- **GIVEN** an application whose app layout is the generator's base layout
- **WHEN** the accounts wiring is applied
- **THEN** the layout calls the account bar component

#### Scenario: a hidden-form courtesy is not the guard {#platform/FR-232/S4}
- **GIVEN** the application of S1 and a signed-in member whose role may not run the operation
- **WHEN** they submit the drawn form
- **THEN** the operation is refused and nothing is written
