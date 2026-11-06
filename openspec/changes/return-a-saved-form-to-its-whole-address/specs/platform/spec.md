## ADDED Requirements

### Requirement: `platform/FR-226` - a submitted form returns the person to the address they sent it from

After a person submits a form on a generated page, saved or refused,
they SHALL land on the address they submitted it from, path and query,
in both renders. A plain form SHALL return only to an address the
application serves; any other address SHALL fall back to the page the
form belongs to.

#### Scenario: a searched list stays searched {#platform/FR-226/S1}
- **GIVEN** a plain page with a searched and paged list at `/?q=milk&page=2`
- **WHEN** the person adds a row there, and then submits the same form with a required input blank
- **THEN** both responses redirect to `/?q=milk&page=2`, and the refused one shows the refusal there

#### Scenario: a live page keeps its address {#platform/FR-226/S2}
- **GIVEN** a live page at `/?q=milk`
- **WHEN** the person adds a row there
- **THEN** the page's address is still `/?q=milk`

#### Scenario: an address on another host is not followed {#platform/FR-226/S3}
- **GIVEN** a plain page's form
- **WHEN** it is posted with `_return` set to `//elsewhere.example/` or to a path the application does not serve
- **THEN** the redirect goes to the form's own page
