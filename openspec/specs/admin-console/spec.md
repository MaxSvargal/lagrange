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

Every admin page except sign-in and enrollment SHALL require a signed-in, enabled operator; any other request SHALL be sent to sign-in. An admin session SHALL end 12 hours after sign-in, whether or not it made requests in between. Signing in SHALL start a new session rather than reuse the one the request carried, and signing out SHALL revoke the session's token.

#### Scenario: a crafted password sign-in is refused when the flag is off {#admin-console/FR-002/S1}

- **WHEN** password sign-in is disabled and a valid operator email and password are posted to the sign-in endpoint
- **THEN** no session is created

#### Scenario: an idle session ends {#admin-console/FR-002/S2}

- **WHEN** an operator's session has made no request for 11 hours
- **THEN** the next request reaches the page
- **AND WHEN** it has made no request for more than 12 hours
- **THEN** the next request is sent to sign-in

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

### Requirement: `admin-console/FR-005` — operators see billing as the provider reports it, and change it only through the provider

The admin app SHALL list subscriptions with their tenant, plan, status, period and overage so far, filterable by status. Past-due subscriptions SHALL be findable in one filter. It SHALL list provider events with their processing outcome, and a failed event SHALL show its error and offer a retry.

Plan changes, cancellations and credits SHALL be item actions that call the provider (`billing/FR-003`), each asking for a reason. None SHALL edit a mirrored field.

#### Scenario: a failed provider event can be retried {#admin-console/FR-005/S1}

- **WHEN** an operator retries a provider event whose processing failed
- **THEN** it is processed again, and its outcome is shown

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

The admin app SHALL show the agent performance figures (`agents/FR-250`) for a period the operator chooses, split by run kind, blueprint and model. It SHALL list browser errors grouped by fingerprint, with count, first and last seen, source and tenant, filterable by source and tenant, each linking to its run or thread where known. Browser errors SHALL NOT be shown to tenants.

#### Scenario: an error links to its run {#admin-console/FR-011/S1}

- **WHEN** an operator opens a browser error recorded from a preview
- **THEN** it links to the variant's run page

### Requirement: `admin-console/FR-009` — operators curate templates and blueprints from their own screens

The admin app SHALL list templates with their state, listed flag, category, position and first-page poster, filterable by state, listed and category. A template's page SHALL show every page's preview and offer list, unlist, retire and edit of its title, summary, category, style tags and position, as controls on the page itself, each asking for a reason. It SHALL say what the template's state means, link the capture and source URLs it came from, and say that its pages are not edited there. It SHALL NOT offer to edit a page's document. Retiring SHALL say that it cannot be undone before it is confirmed.

The admin app SHALL list every blueprint the release ships, with its listing's enabled flag, title, summary and tags, and SHALL show its manifest read-only. It SHALL offer enable, disable and edit of the listing.

#### Scenario: a template's document is not editable {#admin-console/FR-009/S1}

- **WHEN** an operator opens a published template in the admin
- **THEN** its pages are shown as previews, and no control edits their documents

#### Scenario: disabling a blueprint from the admin {#admin-console/FR-009/S2}

- **WHEN** an operator disables `landing` from the blueprint list
- **THEN** its listing shows it disabled, and blueprint choice no longer offers it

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

The admin app SHALL offer a capture form taking up to ten URLs of one site, and SHALL show each capture's stages and pages advancing live, without a reload. It SHALL list captures with their state, and offer retry on a failed one and abandon on any before saving. Review, comparison, fixes and saving SHALL be done from a capture's own page (`design/FR-268`).

A capture's page SHALL show its stages in order, each marked done, current, failed, abandoned or still to come, with the time it took or has taken where the platform still knows it; each page's state within the stage at hand, naming the page being worked on as "page n of m" and, for a page still waiting, what it waits for; and one sentence on what is happening now. Comparison and fix rounds SHALL be counted on the stage and on each page, with the last comparison's mismatch per width. A page paused at its turn limit SHALL say so and offer to continue it.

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

An admin list SHALL NOT offer a row an item action that its state rules out. A provider event SHALL offer a retry only when its processing failed. A canceled subscription SHALL offer neither a plan change nor a cancellation. Where a row action is not offered, a crafted request for it SHALL change nothing (`admin-console/FR-003`).

#### Scenario: retry is offered on a failed event only {#admin-console/FR-015/S1}

- **WHEN** an operator lists provider events, one failed and one processed
- **THEN** only the failed one offers a retry, and a crafted retry of the processed one leaves it processed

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
