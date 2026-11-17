## MODIFIED Requirements

### Requirement: `accounts/FR-010` — a person has a language

A person MUST have a language, and the product MUST know it before they have
typed anything.

It MUST be defaulted from what the browser asked for on first contact, and MUST
be changeable explicitly by the person. An explicit choice MUST outrank the
browser's request from then on, including on a later visit from a browser
asking for something else — a person who chose a language chose it, and a
header is a preference someone else's software expressed on their behalf.

The set of languages MUST be closed, and it MUST be English plus the
languages the product declares. A request for a language the product does
not have MUST resolve to one it does, rather than producing a screen where
some sentences are translated and the rest are not.

The language belongs to the person, not to an organization, a workspace or a
conversation. A person who is a member of several organizations reads one
language across all of them.

#### Scenario: the browser's request is the default {#accounts/FR-010/S1}

- **WHEN** a person is first seen and the browser asks for a supported language
- **THEN** that becomes their language
- **AND** nothing asked them to choose

#### Scenario: a choice outranks the header {#accounts/FR-010/S2}

- **WHEN** a person chooses a language explicitly
- **THEN** it is their language from then on
- **AND** a later request whose browser asks for a different language does not
change it

#### Scenario: the language survives the session {#accounts/FR-010/S3}

- **WHEN** a person returns after their session has ended
- **THEN** they are still reading the language they were reading before

#### Scenario: an unsupported language is decided, not discovered {#accounts/FR-010/S4}

- **WHEN** a browser asks for a language the product does not have
- **THEN** the person is given a supported language
- **AND** no screen mixes a translated sentence with an untranslated one

#### Scenario: a declared language is offered and chosen by its own name {#accounts/FR-010/S5}

- **GIVEN** a product that declares `zh` named "中文"
- **WHEN** a browser asks for `zh-CN`, and the person opens the language list
- **THEN** their language is `zh`
- **AND** the list offers English and "中文", each named in itself

#### Scenario: a language the product stopped declaring reads as English {#accounts/FR-010/S6}

- **GIVEN** a person whose stored language is `ru`, in a product that no longer declares `ru`
- **WHEN** they sign in
- **THEN** they read English and nothing raises
- **AND** their row still holds `ru`, and the unknown value is logged once
