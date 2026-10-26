# admin-console Specification

## Purpose
What the platform's owners see and can do in the admin app: where it is served, how it keeps its sessions apart from the customer app, and the rules every admin screen follows.

## Requirements

### Requirement: `admin-console/FR-001` — the admin app is served on its own origin, and only there

The admin app SHALL be served only on the admin origin (`admin.axonn.io` in production, `admin.axonn.local` in dev). Its pages and live socket SHALL NOT answer on any customer origin, and customer pages SHALL NOT answer on the admin origin.

Its session cookie SHALL be host-only on the admin origin, `Secure`, `HttpOnly` and `SameSite=Strict`, signed and encrypted with keys of its own. Its live socket SHALL refuse a connection whose origin is not the admin origin.

#### Scenario: an admin path on the customer origin is not found {#admin-console/FR-001/S1}

- **WHEN** an admin page's path is requested on the customer origin
- **THEN** the response is not an admin page

#### Scenario: a foreign origin cannot open the admin socket {#admin-console/FR-001/S2}

- **WHEN** a live socket connection to the admin app presents a customer origin
- **THEN** it is refused

### Requirement: `admin-console/FR-002` — password sign-in exists only while the deployment enables it

The admin app SHALL offer password sign-in only when the deployment enables it by flag. With the flag off, the sign-in page SHALL NOT offer a password form, and a password sign-in request SHALL be refused even if crafted by hand.

Passkey sign-in (`operators/FR-014`) SHALL be offered whatever the flag says. The sign-in page SHALL have an email field marked for passkey autofill and SHALL start a conditional passkey request when it loads, so an operator picks their passkey from that field without a separate button. With the flag off, the page SHALL show only that field and a line saying to pick a passkey, and it SHALL NOT tell an operator without a passkey to set the flag; it SHALL tell them to ask whoever runs the deployment for an enrollment link. A browser without Conditional UI SHALL be told that passkey sign-in needs a browser that offers passkeys from the email field.

Every admin page except sign-in and enrollment SHALL require a signed-in, enabled operator; any other request SHALL be sent to sign-in. An admin session SHALL end 12 hours after sign-in, whether or not it made requests in between. Signing in, by either way, SHALL start a new session rather than reuse the one the request carried, and signing out SHALL revoke the session's token.

#### Scenario: a crafted password sign-in is refused when the flag is off {#admin-console/FR-002/S1}

- **WHEN** password sign-in is disabled and a valid operator email and password are posted to the sign-in endpoint
- **THEN** no session is created

#### Scenario: an idle session ends {#admin-console/FR-002/S2}

- **WHEN** an operator's session has made no request for 11 hours
- **THEN** the next request reaches the page
- **AND WHEN** it has made no request for more than 12 hours
- **THEN** the next request is sent to sign-in

#### Scenario: a passkey signs in with the flag off {#admin-console/FR-002/S3}

- **WHEN** password sign-in is disabled and an operator picks their passkey from the sign-in page's email field
- **THEN** a new session is created and the operator reaches the admin home

#### Scenario: the sign-in page offers the passkey from the email field {#admin-console/FR-002/S4}

- **WHEN** the sign-in page is loaded, with the flag on or off
- **THEN** its email field carries `autocomplete="username webauthn"` and the page has requested passkey options with conditional mediation

### Requirement: `admin-console/FR-003` — nothing in the admin app hard-deletes, except a template an operator deletes on purpose

No admin screen, item action, resource action, bulk action or crafted event SHALL destroy a record, with one exception: a template's Delete (`admin-console/FR-019`), a named action on the template's own page that asks for a fresh code and a reason, says what it removes before it runs, and leaves an audit entry. Every other removal SHALL be a named state change on the record (retire, disable, offboard, archive), and the record SHALL remain readable afterwards.

#### Scenario: a crafted delete event does nothing {#admin-console/FR-003/S1}

- **WHEN** a delete or bulk-delete event is sent to any admin resource's live view
- **THEN** no record is destroyed and the operator is told the action is not available

### Requirement: `admin-console/FR-004` — admin screens act as the operator, through the resource's own actions

Every read and write an admin screen makes SHALL run with the signed-in operator as the actor, through the resource's actions and policies. No admin screen SHALL read or write through the database directly, and none SHALL skip authorization.

Changes SHALL be made through named actions offered as item actions, each with its own form. Admin screens SHALL NOT offer a generic edit form over a resource's attributes.

#### Scenario: an admin write goes through the named action {#admin-console/FR-004/S1}

- **WHEN** an operator changes a record from an admin screen
- **THEN** the change is the resource's named action with the operator as actor
- **AND** it writes the operator audit entry (`operators/FR-004`)

### Requirement: `admin-console/FR-013` — every admin response is hardened for a privileged origin

Every admin response SHALL carry:

- a content security policy that loads scripts only from the admin origin and forbids framing the admin (`frame-ancestors 'none'`);
- `Strict-Transport-Security`;
- `Cache-Control: no-store`, so no shared or back-button cache keeps a page of customer data;
- `Referrer-Policy: no-referrer`, so no admin URL leaks to a linked site;
- `X-Robots-Tag: noindex`.

#### Scenario: an admin page carries the headers {#admin-console/FR-013/S1}

- **WHEN** the sign-in page or any signed-in admin page is requested
- **THEN** the response carries each header above

### Requirement: `admin-console/FR-005` — operators see billing as the platform records it, and change it only through the payment provider

The admin app SHALL list subscriptions with their tenant, plan, status and period, filterable by status. Past-due subscriptions SHALL be findable in one filter.

It SHALL list the provider events stored before the platform owned subscriptions, read only, with their processing outcome.

Plan changes, cancellations and credits SHALL be item actions that call the provider (`billing/FR-003`), each asking for a reason. None SHALL edit a mirrored field.

#### Scenario: a failed provider event can be retried {#admin-console/FR-005/S1}

- **WHEN** an operator lists the stored provider events, one of them failed
- **THEN** each shows its processing outcome, and none is processed again, since the platform processes no provider subscription event

#### Scenario: past-due subscriptions in one filter {#admin-console/FR-005/S2}

- **WHEN** an operator filters subscriptions by past due
- **THEN** exactly the past-due subscriptions are listed

### Requirement: `admin-console/FR-006` — operators find any tenant or user from one list each

The admin app SHALL list every tenant with its state, plan, member count, created date and current-period platform-funded tokens. The list SHALL be filterable by state and plan and searchable by tenant name and by a member's email. The house tenant SHALL be marked (`operators/FR-005`).

It SHALL list every user with their email, memberships, whether sign-in is locked, and last sign-in, searchable by email.

Both lists SHALL page on the server. A list SHALL NOT load every row to filter or count it.

#### Scenario: find a tenant by a member's email {#admin-console/FR-006/S1}

- **WHEN** an operator searches the tenant list for a member's email
- **THEN** the tenants that member belongs to are listed

#### Scenario: the house tenant is marked {#admin-console/FR-006/S2}

- **WHEN** an operator opens the tenant list
- **THEN** the house tenant is shown as the platform's own

### Requirement: `admin-console/FR-007` — a tenant's page shows its people, projects, spending and history, read-only

A tenant's page SHALL show:

- its members, with their sign-in history;
- its projects;
- platform-funded and own-credential consumption for the current and previous period;
- the tenant's audit events, newest first.

Records that belong to a tenant and need one to be read SHALL be reached from that tenant's page, which supplies the tenant; no admin screen SHALL ask the operator to choose a tenant for them separately.

Opening the page SHALL be recorded as an operator read of that tenant (`operators/FR-004`).

#### Scenario: opening a tenant's page is audited {#admin-console/FR-007/S1}

- **WHEN** an operator opens a tenant's page
- **THEN** an operator read of that tenant is recorded

### Requirement: `admin-console/FR-008` — offboarding a tenant asks the operator to name it

Beginning a tenant's offboarding from the admin SHALL require the operator to type the tenant's name and give a reason, and SHALL say what offboarding does before it is confirmed. Suspending and resuming SHALL require a reason. None of the three SHALL be offered for the house tenant.

#### Scenario: a mistyped name does not offboard {#admin-console/FR-008/S1}

- **WHEN** an operator confirms offboarding with a name that is not the tenant's
- **THEN** the tenant's state is unchanged

### Requirement: `admin-console/FR-010` — operators read any chat and run end to end, and change nothing

The admin app SHALL list threads across tenants, filterable by tenant, date and outcome, paged on the server. A thread's page SHALL show its messages, each with its fate, beside the runs it started. A run's page SHALL show, in order:

- every stage with its role, attempt, duration, outcome and self-check;
- every run event in sequence;
- its decision gates;
- its tokens and cost;
- the browser errors recorded for its variants.

A run's events SHALL be read a page at a time, in sequence, with the rest a click away, so a long run's page opens without reading its whole history.

These screens SHALL be read-only: none SHALL retry, cancel or edit a run or a message. Opening a thread or run SHALL be recorded as an operator read of its tenant (`operators/FR-004`).

#### Scenario: a failed run shows where it failed {#admin-console/FR-010/S1}

- **WHEN** an operator opens a run that failed at its verifier stage
- **THEN** the timeline shows every stage up to the verifier, the verifier's outcome, and the run's terminal cause

#### Scenario: a run shows the browser errors recorded for it {#admin-console/FR-010/S2}

- **WHEN** an operator opens a run whose preview reported a browser error
- **THEN** the run's page lists that error, linking to its entry in the browser error list

#### Scenario: a long run's events come a page at a time {#admin-console/FR-010/S3}

- **WHEN** an operator opens a run with more events than one page holds, and asks for more
- **THEN** the first page shows the earliest events in sequence, and the next page continues from the last one shown, with none repeated or skipped

### Requirement: `admin-console/FR-011` — operators see agent performance for a period, and browser errors grouped by cause

The admin app SHALL show the agent performance figures (`agents/FR-250`) for a period the operator chooses, split by run kind, render, catalog item and model. It SHALL list browser errors grouped by fingerprint, with count, first and last seen, source and tenant, filterable by source and tenant, each linking to its run or thread where known. Browser errors SHALL NOT be shown to tenants.

#### Scenario: an error links to its run {#admin-console/FR-011/S1}

- **WHEN** an operator opens a browser error recorded from a preview
- **THEN** it links to the variant's run page

### Requirement: `admin-console/FR-009` — operators curate templates and catalog items from their own screens

The admin app SHALL list templates with their state, listed flag, category,
position and first-page poster, filterable by state, listed and category. A
template's page SHALL show every page's preview and offer list, unlist, retire
and edit of its title, summary, category, style tags and position, as controls
on the page itself, each asking for a reason. It SHALL say what the template's
state means, link the capture and source URLs it came from, and say that its
pages are not edited there. It SHALL NOT offer to edit a page's document.
Retiring SHALL say that it cannot be undone before it is confirmed.

The admin app SHALL list every catalog item the release ships, with its
listing's enabled flag, title, summary and tags, and SHALL show its
description read-only: what it requires, its secrets, settings and hosts. It
SHALL offer enable, disable and edit of the listing.

#### Scenario: a template's document is not editable {#admin-console/FR-009/S1}

- **WHEN** an operator opens a published template in the admin
- **THEN** its pages are shown as previews, and no control edits their documents

#### Scenario: disabling an item from the admin {#admin-console/FR-009/S2}

- **WHEN** an operator disables `contact` from the item list
- **THEN** its listing shows it disabled, and no new run is offered it

#### Scenario: the template list shows a published template's poster {#admin-console/FR-009/S3}

- **WHEN** an operator lists templates, one published and one draft
- **THEN** the published one shows its recorded poster, loaded from Studio's origin, and the draft shows none

#### Scenario: a template is managed from its own page {#admin-console/FR-009/S4}

- **WHEN** an operator opens a published, listed template's page and unlists it with a reason
- **THEN** the template is unlisted, the page shows it unlisted and now offers to list it, and retiring asks for a fresh code before it runs

#### Scenario: an operator gives a template a second site type {#admin-console/FR-009/S5}

- **WHEN** an operator checks `ecommerce` beside `landing` on a template's page and saves with a reason
- **THEN** the template holds both site types, and the list filtered by `ecommerce` shows it

#### Scenario: Edit in studio hands off to the studio for that template {#admin-console/FR-009/S6}

- **WHEN** an operator presses Edit in studio in a template page's header
- **THEN** the admin answers with a redirect to the studio origin's handoff address
- **AND** an audit entry names the operator and the template

### Requirement: `admin-console/FR-012` — operators start, follow and review captures from the admin

The admin app SHALL offer a capture form taking up to ten URLs from any sites, and SHALL show each capture's stages and pages advancing live, without a reload. It SHALL list captures with their state, and offer retry on a failed one and abandon on any before saving. Review, comparison, fixes and saving SHALL be done from a capture's own page (`design/FR-268`).

#### Scenario: progress appears without a reload {#admin-console/FR-012/S1}

- **WHEN** an operator watches a capture while its second page finishes capturing
- **THEN** that page shows as captured without the operator reloading

#### Scenario: the stages read done, current and to come, with their times {#admin-console/FR-012/S2}

- **WHEN** an operator opens a capture analysing the first of its two captured pages, after capturing ran for three minutes
- **THEN** capturing shows done in 3 min, analysing shows current, adapting and review show still to come, and the page says the analyst is reading page 1 of 2

#### Scenario: a waiting page says what it waits for {#admin-console/FR-012/S3}

- **WHEN** an operator opens a capture loading the first of its three pages
- **THEN** the first page shows as loading now, and the other two say they start after page 1

#### Scenario: a page paused at its turn limit offers Continue {#admin-console/FR-012/S4}

- **WHEN** a page's role pass stopped at its turn limit
- **THEN** the page's progress line says it paused and offers Continue, and the sentence says which page paused

#### Scenario: comparison and fix rounds are counted {#admin-console/FR-012/S5}

- **WHEN** a page in review was compared twice and fixed once
- **THEN** its progress line counts the rounds and gives its last mismatch per width, and the comparing stage counts every page's rounds

#### Scenario: review offers Edit in studio beside Save {#admin-console/FR-012/S6}

- **WHEN** an operator opens a capture ready for review
- **THEN** the page offers Save, Edit in studio and Abandon, and still offers Compare and a fix note

### Requirement: `admin-console/FR-014` — a crafted or stale event never takes an admin page down

An admin page SHALL stay up when it receives an event it cannot act on: an unknown event, an event naming a row, section or target the page does not hold, or one missing a field it needs. It SHALL keep what the operator had on screen, change nothing, and record the event where the platform's logs will show it. When the operator's own action is what failed, the page SHALL say so.

#### Scenario: a crafted event leaves the page as it was {#admin-console/FR-014/S1}

- **WHEN** a signed-in admin page receives an event with an unknown name or with fields it does not expect
- **THEN** the page is still connected and shows what it showed before
- **AND** no record has changed

### Requirement: `admin-console/FR-015` — a row offers only the actions that can apply to it

An admin list SHALL NOT offer a row an item action that its state rules out. A provider event SHALL offer no action, because the platform processes none. A canceled subscription SHALL offer neither a plan change nor a cancellation. Where a row action is not offered, a crafted request for it SHALL change nothing (`admin-console/FR-003`).

#### Scenario: retry is offered on a failed event only {#admin-console/FR-015/S1}

- **WHEN** an operator lists provider events
- **THEN** none offers a retry, and a crafted retry of one changes nothing

#### Scenario: a canceled subscription offers no plan change or cancellation {#admin-console/FR-015/S2}

- **WHEN** an operator lists subscriptions, one active and one canceled
- **THEN** the canceled one offers neither a plan change nor a cancellation, and the active one offers both

### Requirement: `admin-console/FR-016` — a tenant named on an admin screen links to its page

Wherever an admin list or page shows the tenant a record belongs to, it SHALL link to that tenant's page (`admin-console/FR-007`), so the operator never copies an id to find the tenant.

#### Scenario: a thread links to its tenant {#admin-console/FR-016/S1}

- **WHEN** an operator opens the thread list, a thread's page or one of its runs
- **THEN** each shows the thread's tenant as a link to `/tenants/<id>`

### Requirement: `admin-console/FR-018` — a template's page shows its version history, and an operator can restore a version as the latest

A template's page SHALL list its versions, newest first: the current pages as the latest, then each revision (`design/FR-278`). Each version SHALL show its number, when it was saved, by which operator and from which editing conversation (the first version: when it was drafted, by the platform), and how many pages it holds. An operator SHALL be able to open a version and see its pages read-only: each page's path, title and document as text, never rendered on the admin origin (`admin-console/FR-009/S1`).

An operator SHALL be able to restore an earlier version as the latest, with a reason. A restore SHALL save that version's pages into the template as a new save does (`design/FR-275`): the current pages become the next revision, and the restored pages get the digest of their documents. History SHALL never be rewritten: no revision is changed or removed by a restore.

#### Scenario: the history lists every version with who and when {#admin-console/FR-018/S1}

- **WHEN** an operator opens a template saved twice from the studio
- **THEN** the page lists three versions, the latest first, each with its number, time, operator and page count
- **AND** opening revision 1 shows its pages' documents read-only

#### Scenario: restoring a version saves it as the latest and keeps history {#admin-console/FR-018/S2}

- **WHEN** an operator restores revision 1 of a template saved twice, with a reason
- **THEN** the template holds revision 1's pages under their digest, revision 3 holds the pages it replaced, and revisions 1 and 2 are unchanged
- **AND** an audit entry names the operator, the template and the restored revision

### Requirement: `admin-console/FR-019` — an operator deletes a template from its page, after seeing what goes

A template's page SHALL offer **Delete**. Pressing it SHALL open a confirmation that lists what will be removed before anything is: the template, its number of pages, revisions and editing conversations' bindings, its asset links, the files that will be removed and the files that will be kept because something else uses them, and how many designs were started from it, which keep working (`design/FR-277`). The confirmation SHALL say that deleting cannot be undone, and SHALL ask for a reason and a fresh code (`operators/FR-008`), as Retire does. A refused code or a missing reason SHALL delete nothing and say why.

After a delete, the operator SHALL land on the template list, which no longer holds the template, and an audit entry SHALL name the operator, the template, its slug and digest, and the reason.

#### Scenario: Delete shows what goes and needs a fresh code {#admin-console/FR-019/S1}

- **WHEN** an operator presses Delete on a template with two pages and one revision, then confirms with a wrong code
- **THEN** the confirmation listed two pages and one revision before the code was asked for
- **AND** the template is unchanged and the page says the code was refused

#### Scenario: a confirmed delete removes the template and is audited {#admin-console/FR-019/S2}

- **WHEN** the operator confirms with a current code and a reason
- **THEN** the operator is on the template list, which does not hold the template
- **AND** an audit entry names the operator, the template and the reason

### Requirement: `admin-console/FR-017` — operators watch a capture's agents work

A capture's page SHALL show what its analyst and adapter say and do while they work: their prose, each tool call with short arguments and its details folded, each tool result summarised, errors, and how each call ended, each line naming its role and page. Lines SHALL appear as they are produced, without a reload, newest last, and the list SHALL follow new lines while the reader is at its bottom. The page SHALL keep a bounded number of lines. A page opened while a role is working SHALL show what it said before, as far as the platform still holds it.

#### Scenario: the adapter's work appears as it happens {#admin-console/FR-017/S1}

- **WHEN** an operator watches a capture while its adapter says something, reads a file and has a tool refused
- **THEN** the prose, the call with its file and the refused result appear on the page without a reload, marked as the adapter's on page 1, and the list never holds more than its bound

#### Scenario: a page opened mid-run shows what came before {#admin-console/FR-017/S2}

- **WHEN** an operator opens a capture after its analyst has already spoken
- **THEN** what the analyst said is on the page

### Requirement: `admin-console/FR-051` — a lane method's page shows what the lane is sent

The prompt page of a lane method MUST show every part a lane of it is sent,
as the draft on the page would send it (`agents/FR-306`). Each part MUST
show its owner, a token estimate, and where it is edited: on this page, as
another prompt subject linked from the part, or nowhere. The page MUST show
the research rounds' method and the workspace files. A lane method that
researches first MUST offer its research method in the draft.

#### Scenario: every part and where it is edited {#admin-console/FR-051/S1}

- **WHEN** an operator opens `/agents/prompts/lane.refero`
- **THEN** the page shows the system prompt, the run's frame, the environment,
  the studio router, the craft skill and the method
- **AND** the environment links to `partial.lane.environment`, the research
  rounds and the workspace files are listed, and the draft offers `research`

#### Scenario: the draft shows at once {#admin-console/FR-051/S2}

- **WHEN** the operator edits the method in the draft
- **THEN** the method part shows the edited text

### Requirement: `admin-console/FR-020` — review says while the platform is still fixing, and lets the operator stop it

While a capture's pages are still in their equality passes (`design/FR-283`),
its review stage SHALL read "Ready for review · fixing" with the round in
progress and the score's trend, not that it waits for the operator, and its
clock SHALL stop when the passes end. A page in its passes SHALL offer
"Stop fixing", which ends the remaining passes and keeps the best
adaptation. Each page SHALL show its last comparison's ranked differences
beside the comparison's pictures, and a table of its passes with each
pass's kind, round, duration, turns, cost, score before and after and
whether it was kept or reverted.

#### Scenario: fixes in flight are said {#admin-console/FR-020/S1}

- **WHEN** an operator opens a capture ready for review whose page is in its second fix, its score 37 then 26
- **THEN** the review stage reads fixing 2/2 with 37→26, not waiting for you, and the page offers Stop fixing

#### Scenario: stopping keeps the best {#admin-console/FR-020/S2}

- **WHEN** the operator presses Stop fixing on a page in its passes
- **THEN** no further pass runs, the page keeps its best adaptation, and its passes show as stopped

#### Scenario: differences and passes are shown {#admin-console/FR-020/S3}

- **WHEN** an operator opens a page compared twice and fixed once
- **THEN** the page lists the last comparison's differences per width and a row per pass with its times and scores

### Requirement: `admin-console/FR-040` — each agent has one page holding its settings

The admin SHALL show one page per agent subject, at the address the
subject's profile page had, with these sections: Overview (the agent's job,
where it sits in the pipeline, what it reads and what it hands on), Prompt
(the prompt version each layer names and a link to the subject's prompt
page), Model (the resolved tier and model, fallback, effort ladder and turns),
Tools, Variants (the layers by scope with their versions) and Metrics (the
last 30 days' stages, tokens and walls, when any were recorded). Every
effective value SHALL come first and name where it came from; a value a layer
set SHALL be marked as an override, and a value a plan cap lowered SHALL say
so. Every change the page makes SHALL be published as a new audited version.

#### Scenario: the agent page shows the effective settings by section {#admin-console/FR-040/S1}

- **WHEN** an operator opens the page of `coder` with a global layer setting
  its turns
- **THEN** the page shows the Overview, Prompt, Model, Tools, Variants and
  Metrics sections
- **AND** the Model section shows the turns the layer set, marked as an
  override naming that layer, and the tier with the model it resolves to

### Requirement: `admin-console/FR-041` — prompts are reachable from the admin

The admin SHALL list every prompt subject on a prompts index reachable from
its navigation, each linking to that subject's prompt page. Each row of the
agent comparison view and each agent page SHALL link to the agent's prompt
page when the agent has one.

#### Scenario: an operator reaches a prompt from the navigation and the matrix {#admin-console/FR-041/S1}

- **WHEN** an operator opens the prompts index
- **THEN** it lists `coder` with a link to its prompt page
- **AND** the agents comparison view's `coder` row links to the agent page
  and to the prompt page

### Requirement: `admin-console/FR-042` — an operator chooses an agent's tools

An operator granted agent configuration SHALL be able to choose, on the agent
page, the built-in CLI tools and the platform tools an agent may call, and
save the choice as a new profile layer version with a note. Each tool SHALL
be labelled with the harness that provides it — the Claude Code CLI's
built-in tools or the platform's tools served over MCP — and one line saying
what it does. The CLI's default tool set SHALL be shown as the explicit list
of tools it contains, marked as the harness default. A platform tool the
agent's stage grant cannot hold SHALL be shown disabled with the reason and
SHALL NOT be grantable.

#### Scenario: an operator narrows an agent's tools {#admin-console/FR-042/S1}

- **WHEN** a permitted operator opens the tool editor of `coder`, which runs
  on the CLI's default tools, keeps `Read` and `Grep` and saves with a note
- **THEN** the editor showed the default set as an explicit list marked as
  the harness default, each tool with its harness
- **AND** a new global layer version for `coder` sets its tools to `Read`
  and `Grep`

#### Scenario: a tool the grant forbids is disabled {#admin-console/FR-042/S2}

- **WHEN** a permitted operator opens the tool editor of `briefer`
- **THEN** the platform tool `inspect_app` is shown disabled with the reason
  that the briefer's stage is not granted it

### Requirement: `admin-console/FR-035` — the tiers page names every model and the fallback's source

The model tiers page MUST show, for every tier, the model it runs on and
whether that binding is shipped or published, and MUST show the CLI fallback
model each launch names by default and that it comes from the environment's
configuration, not from a tier.

#### Scenario: every tier and the fallback {#admin-console/FR-035/S1}

- **WHEN** an operator opens the model tiers page with no published binding
- **THEN** every tier shows a model, `fast` showing the configured small model
- **AND** the page names the fallback model, or none, and its source

### Requirement: `admin-console/FR-036` — the map groups its findings

The system map MUST show the atlas's findings grouped by severity, each with
its one line of what to do, and a badge with the count of findings.

#### Scenario: findings grouped with a count {#admin-console/FR-036/S1}

- **WHEN** an operator opens the system map and the atlas has findings
- **THEN** each finding appears under its severity with what to do
- **AND** a badge shows how many findings there are

### Requirement: `admin-console/FR-037` — two diagrams drawn in the browser, linked to each node's settings

The system map MUST offer a compact diagram of the whole system and a
detailed diagram whose layers the operator switches (artifacts, skip and
repair edges, findings, each node's profile). Every role or lane node in both
MUST link to its profile page, and every node card MUST link to its prompt
where it has one. When a diagram cannot be drawn, the card MUST say what
failed and that the source shown is the fallback.

#### Scenario: both diagrams and their links {#admin-console/FR-037/S1}

- **WHEN** an operator opens the system map
- **THEN** the page carries the global diagram's and the detailed diagram's
  sources, each linking every role node to its profile page

#### Scenario: a layer switched off {#admin-console/FR-037/S2}

- **WHEN** the operator switches off the artifacts layer
- **THEN** the detailed diagram's source no longer draws the artifacts

#### Scenario: a diagram that cannot be drawn says so {#admin-console/FR-037/S3}

- **WHEN** the diagram module cannot be loaded or the source cannot be drawn
- **THEN** the card shows what failed and that the source below is the
  fallback

### Requirement: `admin-console/FR-032` — a run's page says what each stage ran with, what it spent, and where it hit a wall

Beyond what `admin-console/FR-010` lists, a run's page SHALL show:

- for each stage, its manifest (`agents/FR-290`), with the digest a click
  away from every other stage that shares it;
- for each stage, its tokens by kind, cost, turns, API time and tool calls by
  tool;
- the run's walls (`agents/FR-291`) in order, each on the stage it happened
  in, and linked to the event that met its condition where there is one.

The page SHALL read all of this through the run's report (`agents/FR-263`) and
stays read-only, as `admin-console/FR-010` requires.

#### Scenario: an operator sees why a run struggled {#admin-console/FR-032/S1}

- **WHEN** an operator opens a run whose coder called the same tool three
  times in a row and whose verifier then failed twice on the same failures
- **THEN** the page shows a `repeated_tool_call` wall on the coder stage and
  a `same_verifier_failure` wall on the second verifier stage

#### Scenario: an operator sees what a stage ran with {#admin-console/FR-032/S2}

- **WHEN** an operator opens a run
- **THEN** each stage that launched a harness shows its model, effort, tools,
  instruction digest and harness version

### Requirement: `admin-console/FR-033` — the performance page reads per stage, per configuration and per wall

The performance page (`admin-console/FR-011`) SHALL also show the per-stage
figures of `agents/FR-292` for each role, over the same period. An operator
SHALL be able to split a role's figures by manifest digest, and to open from a
wall code the runs that hit it in the period.

#### Scenario: comparing two configurations {#admin-console/FR-033/S1}

- **WHEN** an operator splits the verifier's figures by configuration for a
  period holding two digests
- **THEN** the page shows each digest's stage count, median tokens, tool
  calls and wall rate side by side

#### Scenario: from a wall to its runs {#admin-console/FR-033/S2}

- **WHEN** an operator opens the `edit_drought` count for the coder
- **THEN** the page lists the runs in the period with that wall, each linking
  to its run page

### Requirement: `admin-console/FR-023` — an operator who configures agents publishes layers, tiers and caps, and every publish is a version

An operator SHALL be able to change profile layers, tier bindings and plan
caps only if they hold the `configures_agents?` permission. Every other
operator SHALL see the same pages read-only. The permission SHALL be granted
and revoked only through the operator's admin page, and recorded in the audit
log.

Each change SHALL be published as a new version with a required note. A
published version SHALL never change. The page SHALL show a subject's
versions at each scope, with author, note and time, and the field-by-field
difference from the previous version.

Rolling back SHALL publish the chosen older version's settings again as a new
version, so the history only grows. Every publish SHALL be recorded in the
audit log (`operators/FR-004`), naming the subject, scope and version.

A publish SHALL apply to stages launched after it. A stage already running is
never changed.

#### Scenario: a read-only operator cannot publish {#admin-console/FR-023/S1}

- **WHEN** an operator without the permission opens the coder's page
- **THEN** they see its layers and versions, and no control to publish

#### Scenario: a rollback is a new version {#admin-console/FR-023/S2}

- **WHEN** an operator rolls the coder's global layer back from version 3 to
  version 1
- **THEN** version 4 is published with version 1's settings, and the audit
  log records it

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
now. `mix axonn.config.resolve <subject> --tenant <id>` SHALL print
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

### Requirement: `admin-console/FR-025` — the system map and the inspector show what the agent system is, and what each agent gets and gives

The admin SHALL show the system map, drawn from the atlas (`agents/FR-278`):

- the stages in order, with lanes and gates;
- one node per role, listing its passes when it has more than one (the
  planner's `brief`, `settle` and `accept`);
- the design lanes as the designer node, with their skills and tools;
- each role's job in a few words ("product plan: what the person gets",
  "build plan: how to change the code"), from the role's declaration;
- the artifacts the stages share (the product plan, the build steps, the
  chosen design), each with its one author role and the stages that read it
  or propose changes to it (ADR 0007 decision 9);
- on each node: the resolved tier, model, effort ladder, tools and prompt
  version (`shipped` or a registry version) for a chosen plan;
- a link from each node to its role's row on the performance page
  (`admin-console/FR-033`), which owns the figures.

Choosing a node SHALL open its inspector, which shows:

- the passes;
- each pass's inputs, and the stage that produces each one;
- the output contract, and the stages that read each key, with unconsumed
  keys flagged;
- hooks and gates;
- granted platform tools and their ceilings;
- the profile's layers, linked to their pages (`admin-console/FR-024`).

A data-flow table SHALL list every handoff key with its producer, the stages
that carry it forward, and its readers.

These views SHALL be read-only, and open to every operator.

#### Scenario: the map follows the code {#admin-console/FR-025/S1}

- **WHEN** the pipeline declares the planner's `accept` pass after the
  design selection
- **THEN** the map shows the planner node with its three passes and the
  `acceptance_answers` gate, with no change to the map's code

#### Scenario: the inspector flags an unread output {#admin-console/FR-025/S2}

- **WHEN** an operator opens a fixture role's inspector, and its output key
  `notes` has no reader
- **THEN** `notes` is flagged as unconsumed in the output contract and in
  the data-flow table

#### Scenario: the designer is the lanes {#admin-console/FR-025/S4}

- **WHEN** an operator opens the map of a pipeline with no `designer` role
  stage (`agents/FR-268`)
- **THEN** the designer node stands for the design lanes, with their skills,
  and the planner node lists its `brief`, `settle` and `accept` passes

#### Scenario: one author per artifact {#admin-console/FR-025/S3}

- **WHEN** an operator opens the map
- **THEN** the product plan and the acceptance tests show the planner as their
  author, the engine as
  the writer of its revisions by rule, and the build stages as proposers
- **AND** the build steps and the scaffold recipe show the coder as their
  author

### Requirement: `admin-console/FR-026` — a recorded stage shows what its model saw, layer by layer

A stage's page SHALL show its prompt as the layers it was assembled from.
For each layer, the page shows:

- its name;
- its source: code (`shipped`), a registry prompt version, the run, or the
  person;
- its text, readable on demand;
- an estimated token share.

The estimates SHALL be scaled so they add up to the stage's recorded input
tokens, and are labelled as estimates.

Sections the session already held SHALL be shown as carried over, not resent
(`RunStage.sent_sections`).

The layers SHALL be rebuilt by the same assembly the launch uses, from the
stage's recorded input and the prompt version its manifest names. Only the
instruction layers are compared with the manifest: their template digest is
computed the way the instruction digest on the manifest was
(`agents/FR-290`), never over text that holds the person's words or the
run's materials. When the two differ, the page SHALL say that the code has
changed since the stage ran, and show the rebuilt text as current, not as
what was sent.

The person's own words SHALL be shown only to operators allowed to read that
tenant, and opening them SHALL be recorded as a tenant read
(`operators/FR-004`).

#### Scenario: the layers of a coder stage {#admin-console/FR-026/S1}

- **WHEN** an operator opens a coder stage's context view
- **THEN** they see the method, the output contract, the blueprint, the plan
  and the person's instruction as separate layers, each with its source and
  estimated share

#### Scenario: the code moved since the stage {#admin-console/FR-026/S2}

- **WHEN** the coder's method text has changed since a stage ran
- **THEN** the context view says the rebuilt prompt differs from what was
  sent

#### Scenario: an unchanged stage is trusted {#admin-console/FR-026/S3}

- **WHEN** an operator opens a coder stage whose method has not changed since
  it ran
- **THEN** the context view shows no difference warning, although the
  person's instruction is part of the prompt

### Requirement: `admin-console/FR-027` — the server side shows what is running now

The admin SHALL show live work, refreshed while open:

- each Oban queue's available, executing and scheduled counts, and the age of
  its oldest available job;
- live harness processes per run and lane, from the runtime registries, with
  their age and the platform tools their MCP grant holds;
- held stage leases and their holders;
- running sandboxes;
- walls of kind invariant from the last 24 hours, with their repair times
  (`agents/FR-265`).

A process with no live run, or a lease whose run has ended, SHALL be shown as
orphaned. The view SHALL be read-only.

#### Scenario: a stuck queue is visible {#admin-console/FR-027/S1}

- **WHEN** the oldest available job on the `agent_runs` queue is 10 minutes old
- **THEN** the queue row shows that age, marked as late

### Requirement: `admin-console/FR-028` — a run's page shows its timeline as swimlanes

A run's page SHALL show a timeline with one lane per stage attempt and per
design lane. Gates appear as pauses, with who was waited on and for how long.
Walls appear as marks on their stage (`agents/FR-291`).

Each lane SHALL link to the stage's manifest, its context view
(`admin-console/FR-026`) and its playback (`agents/FR-264`). The timeline
SHALL be computed from the run's stages, gates and events, with nothing
stored for it.

#### Scenario: a design phase on the timeline {#admin-console/FR-028/S1}

- **WHEN** a run had three design lanes, one of which hit its turn limit, and
  the person took 4 minutes to choose
- **THEN** the timeline shows three parallel lanes, a wall mark on the one that
  hit its limit, and a 4-minute pause on the design choice

### Requirement: `admin-console/FR-021` — a capture's agent output, models and costs are read from the record

A capture's Agent output SHALL be read from the lines its passes stored
(`design/FR-286`), so a capture opened at any time, after a restart too,
shows what its agents said and did; lines produced while the page is open
SHALL still appear without a reload. The output SHALL be filterable to one
page and to one pass, and SHALL show its most recent lines first loaded with
a way to load earlier ones, so a long capture does not render every line at
once. Each pass SHALL offer its transcript as a download, served as a file
and never rendered as a page.

The passes table SHALL show each pass's kind (analyze, adapt or fix), model,
its own cost (`design/FR-287`) and a total row with the capture's cost, which
SHALL read "at least" when a pass's cost is missing. The start form SHALL
offer the adapter's and the fixes' model from the configured list, the
environment's pin preselected. A finished fix pass SHALL offer "Retry with"
and a model, and SHALL NOT offer it while a fix runs on its page.

A capture SHALL offer "Remove agent output", confirmed before it runs, which
removes its output (`design/FR-286`). Once its output is removed, Agent
output SHALL say when, and the passes table SHALL still show each pass's
model and cost.

#### Scenario: output survives a restart {#admin-console/FR-021/S1}

- **WHEN** an operator opens a reviewed capture whose passes stored lines, with nothing left in the live feed
- **THEN** Agent output shows those lines, and choosing one pass shows only that pass's lines

#### Scenario: costs are per pass with a total {#admin-console/FR-021/S2}

- **WHEN** an operator opens a capture whose analyze, adapt and fix passes cost $0.40, $2.18 and $0.50
- **THEN** each row shows its model and its own cost and the total row reads $3.08

#### Scenario: the start form sets the models {#admin-console/FR-021/S3}

- **WHEN** an operator starts a capture choosing claude-opus-5-5 as the fix model
- **THEN** the capture records claude-opus-5-5 for its fixes and the environment's pin for its adapter

#### Scenario: Retry with runs the fix again {#admin-console/FR-021/S4}

- **WHEN** an operator presses Retry with claude-opus-5-5 on a kept fix pass
- **THEN** the page shows a fix running and offers no Retry with while it runs, and the pass it records names the first and claude-opus-5-5

#### Scenario: the operator removes a capture's output {#admin-console/FR-021/S5}

- **WHEN** an operator confirms Remove agent output on a reviewed capture
- **THEN** Agent output says the output was removed and shows none of its lines, and the passes table still shows each pass's model and cost

### Requirement: `admin-console/FR-030` — operators who configure agents define, start, stop and read experiments

The admin SHALL list experiments with their status, routes, plans,
allocation and arms. Defining, starting, stopping and concluding an
experiment, and editing a draft arm's arm-scoped layers, switches included, SHALL need
the `configures_agents?` permission, and each SHALL be recorded in the audit
log.

An experiment's page SHALL show, per arm:

- assigned projects and runs;
- the verifier pass rate;
- median and p95 duration;
- median cost;
- the wall rate and its top walls;
- each guardrail's current value against its threshold.

Below the minimum runs per arm, a figure SHALL be shown with "too few runs to
compare", not as a difference. A stopped experiment SHALL show why it stopped.

The run page SHALL show the run's route, who decided it, the reason, and its
arm.

#### Scenario: a guardrail's state is visible {#admin-console/FR-030/S1}

- **WHEN** an operator opens a running experiment with each arm above its
  minimum runs
- **THEN** each guardrail shows control's value, treatment's value and the
  threshold

#### Scenario: a read-only operator cannot start one {#admin-console/FR-030/S2}

- **WHEN** an operator without the permission opens a draft experiment
- **THEN** they see it, and no control to start it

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

`mix axonn.experiment.replay EXPERIMENT --set GOLDEN` SHALL prepare a replay
and print its estimate, and start it only with `--confirm`.

#### Scenario: a replay shows its cost first {#admin-console/FR-031/S1}

- **WHEN** an operator prepares a replay of 12 items whose routes' median run
  costs $0.80
- **THEN** the page shows an estimate of $19.20 for 24 runs, and nothing
  starts until they confirm

#### Scenario: preferences total per arm {#admin-console/FR-031/S2}

- **WHEN** an operator has recorded 7 `b`, 3 `a` and 2 `same` across 12 pairs
- **THEN** the replay shows arm b preferred 7 to 3, with 2 the same

### Requirement: `admin-console/FR-050` — the admin's plan pages show every sold plan

Every admin page that lists plans (the agent matrix, plan caps, experiments,
the tenant filter, the atlas) SHALL list the plans of `billing/FR-008`, in
their order, and no other.

#### Scenario: the matrix has a column per plan {#admin-console/FR-050/S1}

- **WHEN** an operator opens `/agents`
- **THEN** there is one column for each of Free, Pro, Business and Enterprise
- **AND** with the shipped caps, the Free and Pro columns differ for the coder

### Requirement: `admin-console/FR-034` — the run page shows the run's plan in both voices

The admin run page SHALL show the run's request plan (`agents/FR-273`): every
rung, every item's label, detail and status, the keys that bind it, and the
records each status was derived from. It SHALL also show the project plan's
revisions that the run made or worked against, each with its reason, and
which items each revision added, dropped or changed.

The page reads the same computed plan the studio reads, so the two cannot
disagree.

#### Scenario: an operator sees why an item is in progress {#admin-console/FR-034/S1}

- **WHEN** an operator opens a run whose "build" phase is in progress
- **THEN** the page shows the phase's detail, and the coder stage it is bound
  to, as a link

#### Scenario: an operator sees what a choice changed {#admin-console/FR-034/S2}

- **WHEN** an operator opens a run whose chosen design added a page
- **THEN** the page lists the `chosen_design` revision, with the added page and
  its new key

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

`mix axonn.prompt.render SUBJECT --stage ID [--version N]` SHALL print the same
preview. `mix axonn.config.export | import` SHALL carry the registry too, as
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

### Requirement: `admin-console/FR-022` — a capture page shows each step's target, its per-width scores and breakage, and what its source covers

The passes table of a capture page SHALL show, for each step, its target:
the page rules or the section's name, with its widths. A retry SHALL be
marked as one. Each step SHALL show its score before and after at each
width, and any breakage that reverted it, named with its width. A step
whose edit is written and whose comparison is still to come SHALL read
"Comparing", not running. Stopping a page's steps SHALL leave the outcome
of every pass that had already ended as it was. The page's Fix SHALL run
one more step and SHALL NOT ask for a note; Compare SHALL be offered only
while no step runs. A page whose source covers only part of its height at
a width (`design/FR-292`) SHALL say so beside that width's pictures, with
the share covered. The start form SHALL offer the capture's fidelity
(`design/FR-290`), tokenized preselected.

#### Scenario: a step shows its target and per-width scores {#admin-console/FR-022/S1}

- **WHEN** an operator opens a page whose step for the section "Services" at 390 px was reverted, scoring 4.0 before and 7.0 after at 390
- **THEN** its row names Services at 390, reads reverted, and shows 4.0 → 7.0 at 390

#### Scenario: breakage is named {#admin-console/FR-022/S2}

- **WHEN** a page's step was reverted for text overlapping text at 390 px
- **THEN** its row says the step overlapped text at 390

#### Scenario: a partly covered source is said {#admin-console/FR-022/S3}

- **WHEN** an operator opens a page whose source covers 60% of its height at 1440 px
- **THEN** the page says 1440 px covers 60% of the page

#### Scenario: the start form sets the fidelity {#admin-console/FR-022/S4}

- **WHEN** an operator starts a capture and chooses Exact
- **THEN** the form offered Tokenized preselected, and the capture records exact

#### Scenario: a written step reads Comparing {#admin-console/FR-022/S5}

- **WHEN** an operator opens a page whose step has written its edit and whose comparison has not ended
- **THEN** that step's row reads Comparing

#### Scenario: Fix asks for no note, Compare waits for the steps {#admin-console/FR-022/S6}

- **WHEN** an operator opens an adapted page while a step runs, and again after the steps are done
- **THEN** the page offers no note field on either visit, offers Compare only on the second, and Fix there runs one step

#### Scenario: Stop keeps ended passes as they were {#admin-console/FR-022/S7}

- **WHEN** an operator stops a page's steps after its first adaptation was paused and continued
- **THEN** the paused first adaptation still reads paused, and only the step that was running reads stopped

### Requirement: `admin-console/FR-056` — the tenant list states an operator's plan override

The tenant list SHALL mark each tenant whose plan an operator set by hand (`tenancy/FR-010`) beside the plan it shows, with the words "Set by an operator" and the reason as the mark's title, as the tenant's page does (`admin-console/FR-052`). A tenant with no override SHALL show its plan alone.

#### Scenario: an overridden tenant is marked in the list {#admin-console/FR-056/S1}

- **WHEN** an operator opens the tenant list and one tenant has a plan override while another does not
- **THEN** the overridden tenant's row shows its plan and "Set by an operator", with the reason as the mark's title
- **AND** the other tenant's row shows its plan and no such mark

#### Scenario: clearing the override removes the mark {#admin-console/FR-056/S2}

- **WHEN** the override is cleared and the list is opened again
- **THEN** the tenant's row shows its plan and no mark

### Requirement: `admin-console/FR-054` — a list event with a value the list cannot use leaves the list as it was

An admin list SHALL stay connected, unchanged, when it receives a page-size, filter-preset, filter or search event whose value it cannot use: a page size that is not a whole number, a preset index that is not one or names no preset, a filter field the list does not hold, or a missing or mistyped value. The operator SHALL see a short refusal, no record SHALL change, and the platform's logs SHALL show a warning that names the event and the operator and carries none of the event's values. An event with a usable value SHALL behave as before.

#### Scenario: a page size that is not a number {#admin-console/FR-054/S1}

- **WHEN** a signed-in admin list receives `select-page-size` with the value `oops`
- **THEN** the page is still connected and shows the rows it showed
- **AND** a warning in the logs names the event and the operator and does not contain `oops`

#### Scenario: a preset or filter the list does not hold {#admin-console/FR-054/S2}

- **WHEN** an admin list receives `filter-preset-selected` for a field it has no presets for, for a field it does not have, or with an index that is not a number, and `change-filter` with filters that are not a map
- **THEN** the page is still connected and shows the rows it showed

#### Scenario: a usable page size still applies {#admin-console/FR-054/S3}

- **WHEN** an admin list receives `select-page-size` with one of its page-size options
- **THEN** the list navigates to that page size

### Requirement: `admin-console/FR-055` — a run's page reads its own consumption rows by index

An operator's run page SHALL read the consumption rows of that run through an index on the run, so the cost of opening it grows with the run and not with the table of every tenant's usage.

#### Scenario: the run page's reads use an index on the run {#admin-console/FR-055/S1}

- **WHEN** an operator opens the page of a run that has consumption rows
- **THEN** each read of the consumption table the page makes, planned with sequential scans off, is answered by an index and never by a scan of the table
- **AND** the page shows the run's tokens per model as before

### Requirement: `admin-console/FR-053` — an operator reads a whole chat, a page of messages at a time

A thread's page in the admin SHALL open on the latest page of the conversation's messages, shown oldest first, and SHALL offer the page before the oldest message shown for as long as earlier messages exist. Each request SHALL add the next earlier page above the ones shown, back to the conversation's first message, so that no message of the conversation is out of the operator's reach.

Every message SHALL appear once and in one fixed order: messages written at the same instant SHALL be ordered by a stable tiebreak, so that a page edge repeats none and skips none. A conversation with no more messages than one page holds SHALL offer nothing earlier and SHALL NOT say it shows only the latest.

The screen remains read-only (`admin-console/FR-010`).

#### Scenario: a long chat is read back to its first message {#admin-console/FR-053/S1}

- **WHEN** an operator opens a conversation with more messages than one page holds, and asks for earlier messages until none remain
- **THEN** the first view shows the latest page in order, each request adds the page before the oldest one shown, the first message of the conversation is shown at the end, and the control is gone

#### Scenario: messages written at one instant are not repeated or skipped at a page edge {#admin-console/FR-053/S2}

- **WHEN** a conversation holds more messages than one page, all written at the same instant, and an operator reads it back page by page
- **THEN** every message appears exactly once

#### Scenario: a chat of exactly one page claims no cut {#admin-console/FR-053/S3}

- **WHEN** an operator opens a conversation holding exactly one page of messages
- **THEN** all of them are shown, no control for earlier messages is offered, and the page does not say it shows only the latest

### Requirement: `admin-console/FR-052` — an operator sets and clears a tenant's plan override from the admin

An operator SHALL be able to set a tenant's plan by hand, as the override `tenancy/FR-010` describes, and to clear it, from the tenant's page and from a row of the tenant list. Each SHALL ask for a fresh second factor and for a reason, SHALL be recorded in the tenant's audit events with the operator and the reason, and SHALL NOT be offered for the house tenant.

Setting SHALL be offered for a tenant that is active or suspended and SHALL require a plan. Clearing SHALL be offered only for a tenant on which an override stands. A tenant's page SHALL show an override beside the plan, with its reason.

#### Scenario: the page sets the plan {#admin-console/FR-052/S1}

- **WHEN** an operator sets a tenant's plan from its page, choosing a plan, giving a reason and confirming a code
- **THEN** the tenant holds that plan as an override with that reason
- **AND** the page shows the override and its reason beside the plan, and the reason is in the tenant's audit events

#### Scenario: the page clears the override {#admin-console/FR-052/S2}

- **WHEN** an operator clears a tenant's override from its page with a reason and a code
- **THEN** the tenant holds no override and the page no longer shows one
- **AND** the reason is in the tenant's audit events
- **AND** a tenant with no override is offered no clear

#### Scenario: a row offers what the tenant's standing allows {#admin-console/FR-052/S3}

- **WHEN** an operator opens the tenant list
- **THEN** an active or suspended tenant offers Set plan, a tenant with an override also offers Clear plan override, and the house tenant offers neither
- **AND** the list's Set plan writes the override with the reason

#### Scenario: a reason and a plan are required {#admin-console/FR-052/S4}

- **WHEN** an operator confirms setting a plan with no reason, or with no plan chosen
- **THEN** the dialog says what is missing, asks for no code and changes nothing

### Requirement: `admin-console/FR-057` — a constrained attribute's filter lists its declared values

An admin list page that filters on an attribute with a `one_of`
constraint SHALL offer exactly the constraint's values as options, in
declared order, each labelled through the admin's gettext domain. A value
added to the constraint SHALL appear as an option with no change to the
admin app's source.

#### Scenario: a new state appears in the filter {#admin-console/FR-057/S1}
- **WHEN** an operator opens the effect-runs list and the `state` constraint holds a value added since the page was written
- **THEN** the state filter offers that value and selecting it lists only runs in that state

#### Scenario: options follow the constraint's order {#admin-console/FR-057/S2}
- **WHEN** an operator opens the webhook-deliveries status filter
- **THEN** its options are the `status` constraint's values in declared order

### Requirement: `admin-console/FR-058` — every admin page is mounted and listed once

Every admin LiveResource SHALL be declared once, in `AxonnAdminWeb.Pages`,
with its path, nav group and label. The router SHALL mount exactly the
declared pages and the sidebar SHALL list exactly the declared pages
grouped as declared. A LiveResource module that is not declared SHALL
fail compilation of the admin app.

#### Scenario: a declared page is reachable from the nav {#admin-console/FR-058/S1}
- **WHEN** an operator signs in and clicks each sidebar entry
- **THEN** each opens its page, and the set of entries equals the set of declared pages

#### Scenario: an undeclared LiveResource fails the build {#admin-console/FR-058/S2}
- **WHEN** a module using `AxonnAdminWeb.LiveResource` is added without a `Pages` entry
- **THEN** `mix compile` of `axonn_admin` fails and names the module

### Requirement: `admin-console/FR-059` — the platform admin names no product module; the product declares its pages

The platform part of the admin console SHALL name no product module. A
page that shows product data SHALL live in the product layer and SHALL
be declared by the product: its sidebar entry and any section it adds to
a platform page. The platform's page list SHALL read the product's pages
from that declaration at run time. No platform admin file SHALL name a
product page, even by a short alias, and no platform admin module SHALL
compile against a product module. An operator SHALL see the same
sidebar, the same paths and the same pages as before, and SHALL move
between platform and product pages without a full reload.

#### Scenario: the platform admin names no product module {#admin-console/FR-059/S1}
- **WHEN** the layer check reads every admin lib file
- **THEN** it reports no `upward` line from the admin app
- **AND** it reports no `private` line from the admin app's product pages

#### Scenario: no platform admin file names a product page {#admin-console/FR-059/S2}
- **WHEN** every admin lib file the layer declaration places in `platform` is read as text
- **THEN** none names a site capture, template, item or studio handoff page module, by its full name or a short alias

#### Scenario: an operator sees the same product pages, served from the product layer {#admin-console/FR-059/S3}
- **WHEN** the admin's sidebar and routes are listed
- **THEN** the sidebar still lists site captures, templates and items
- **AND** each of `/captures`, `/captures/:id`, `/templates`, `/templates/:id`, `/items`, a capture's screenshot and a template's studio handoff still resolves
- **AND** the module that serves each is defined in a file the layer declaration places in `product`

### Requirement: `admin-console/FR-060` — any product's run section draws the run's swimlanes

The platform admin SHALL provide the run timeline drawing
`admin-console/FR-028` describes: one row per lane, a row of decision
pauses, and wall marks on their lane. A product's run section SHALL draw
it from a timeline it builds, without naming another product.

#### Scenario: a second product's run section draws swimlanes {#admin-console/FR-060/S1}
- **WHEN** a product's run section renders a timeline with two lanes, one pause and one wall
- **THEN** the run page shows three rows, the pause on the pause row, and the wall mark on its lane

### Requirement: `admin-console/FR-061` — operators see each gateway's sandboxes

The admin gateway page SHALL list, for each gateway, the sandboxes placed
on it with their environment, memory reserved, recent peak memory, site
status (`studio/FR-426`), and the time and detail of their latest restart
and outage records, with sandboxes that are down or restarting first.

#### Scenario: a restarting sandbox is listed first with its last failure {#admin-console/FR-061/S1}
- **GIVEN** a gateway holding three serving sandboxes and one restarting
- **WHEN** an operator opens the gateway page
- **THEN** the restarting sandbox is listed first with its reservation, peak and last failure
