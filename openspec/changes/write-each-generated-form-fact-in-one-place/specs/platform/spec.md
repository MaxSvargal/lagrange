## ADDED Requirements

### Requirement: `platform/FR-243` - every generated form takes its classes from one module

Every operation form the generator writes SHALL take the class of its
form, labels, inputs, selects, textareas, checkboxes, buttons and errors
from one module of the application, `lib/<app>_web/form_style.ex`. The
generator SHALL write that module once, with every class empty, and
SHALL NOT overwrite it afterwards. A hidden input SHALL carry no class.

#### Scenario: a class set once reaches every form {#platform/FR-243/S1}
- **GIVEN** a generated application whose style module gives each part a class
- **WHEN** a create form and an update form are rendered, on a live page and on a plain page
- **THEN** every visible label, input, select, textarea, checkbox, button and form carries its part's class, and no hidden input carries a class

#### Scenario: the build writes the module once {#platform/FR-243/S2}
- **GIVEN** a plan with one entity and one operation
- **WHEN** it is built, the style module is edited, and a second operation is generated
- **THEN** the style module is the edited one, and both forms read their classes from it

### Requirement: `platform/FR-244` - an operation's inputs are written once

The generated dispatcher SHALL name each operation's inputs once, in its
operations list, and every clause that runs the operation and the
operation's generated test SHALL read them from that list.

#### Scenario: the dispatcher holds one list {#platform/FR-244/S1}
- **GIVEN** a plan with one create operation of two inputs
- **WHEN** it is built
- **THEN** the literal list of the two inputs appears once in the dispatcher, and the create clause reads it through `inputs/1`

#### Scenario: a field added in one place saves {#platform/FR-244/S2}
- **GIVEN** the application of S1, with a third input added by hand to the operation's entry and its form
- **WHEN** the form is submitted with all three inputs filled
- **THEN** the saved row holds the third value, and the generated test names no inputs of its own
