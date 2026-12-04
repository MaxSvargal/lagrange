## ADDED Requirements

### Requirement: `web-shell/FR-1949` - the waking screens speak the visitor's language

Each page the cold start serves for a tenant host (starting, unavailable,
not published, and the banner on a saved copy) SHALL be in the first
language of the request's `Accept-Language` the platform translates,
in English otherwise, with `lang` set to match, and SHALL carry
`vary: accept-language`.

#### Scenario: a Russian browser gets the Russian starting screen {#web-shell/FR-1949/S1}
- **WHEN** a stopped host is requested with `Accept-Language: ru-RU,ru;q=0.9,en;q=0.8`
- **THEN** the 503 page has `lang="ru"`, the Russian title and heading, and `vary: accept-language`

#### Scenario: an unsupported or missing language gets English {#web-shell/FR-1949/S2}
- **WHEN** a stopped host is requested with `Accept-Language: de` or with none
- **THEN** the page is the English one with `lang="en"`
