## ADDED Requirements

### Requirement: `accounts/FR-087` - an in-app notification is kept in the person's inbox, once per case

When a release declares the `:in_app` channel, a notification delivered on it
SHALL be kept as an entry in the recipient's inbox for that organization,
with its subject, what it is about, its title, its body and its action
(`accounts/FR-042`). A notification that carries a case key SHALL update the
person's entry with the same subject and case key, replacing its text and
marking it unread, instead of adding an entry. The in-app channel SHALL need
no linked address, and SHALL be offered for every subject like any declared
channel (`accounts/FR-041`).

#### Scenario: a first notification adds an unread entry {#accounts/FR-087/S1}
- **GIVEN** a release that declares `:in_app`, and a member who enabled it for subject `report_failed`
- **WHEN** the member is notified of `report_failed` about report R
- **THEN** their inbox holds one unread entry for `report_failed` about R with the sender's title and body

#### Scenario: the same case updates its entry {#accounts/FR-087/S2}
- **GIVEN** the entry of S1 with case key `report:R`, read by the member
- **WHEN** the member is notified again with case key `report:R` and a new title
- **THEN** the inbox still holds one entry for that case, with the new title, unread

#### Scenario: no in-app channel, no inbox {#accounts/FR-087/S3}
- **WHEN** a release that does not declare `:in_app` notifies a member
- **THEN** no inbox entry is written and the notification goes by the person's other channels

### Requirement: `accounts/FR-088` - a person reads and marks only their own inbox

A person SHALL read their inbox for the organization they are bound to, newest
first and a page at a time, and SHALL read its unread count. They SHALL mark
one entry read, or every entry read at once. Nobody SHALL read, count or mark
another person's entries, a member of the same organization included, and an
entry of one organization SHALL NOT appear while the person is bound to
another.

#### Scenario: marking all read clears the count {#accounts/FR-088/S1}
- **GIVEN** a member with three unread entries in organization O
- **WHEN** they mark all read
- **THEN** the unread count in O is zero and the three entries read as read

#### Scenario: another person's entry is out of reach {#accounts/FR-088/S2}
- **GIVEN** member A with an entry in O, and member B of O
- **WHEN** B lists the inbox, reads the count and marks A's entry read by its id
- **THEN** B sees no entry of A, the count excludes it, and the mark is refused

#### Scenario: another organization's entries stay there {#accounts/FR-088/S3}
- **GIVEN** a person with an entry in O1, now bound to O2
- **WHEN** they list their inbox
- **THEN** the entry of O1 is not listed

### Requirement: `accounts/FR-089` - open pages hear of a committed entry and the new count

After an inbox entry is written or marked, and only once that write has
committed, the platform SHALL broadcast the entry and the person's new unread
count in that organization on one topic for that person and organization. A
write that rolls back SHALL broadcast nothing.

#### Scenario: a new entry reaches an open page {#accounts/FR-089/S1}
- **GIVEN** a subscriber to the topic of member M in organization O
- **WHEN** M is notified in-app in O
- **THEN** the subscriber receives the entry and an unread count one higher, after the entry is readable

#### Scenario: a rolled-back write is silent {#accounts/FR-089/S2}
- **WHEN** an entry is written inside a transaction that then rolls back
- **THEN** the subscriber receives nothing and no entry exists

### Requirement: `accounts/FR-090` - a recipient who cannot read the subject is told on no channel

When a subject's sender answers which of the recipients may read what the
notification is about, the platform SHALL tell only those, on every channel,
asking once for all recipients of one notification. A sender that gives no
answer SHALL leave the recipients as preferences and memberships select them
(`accounts/FR-041`). An answer that fails SHALL tell nobody and SHALL log the
subject and the failure.

#### Scenario: a recipient without access is left out {#accounts/FR-090/S1}
- **GIVEN** two members who enabled subject `deal_won` on email and in-app, and a sender whose readability answer includes only the first
- **WHEN** a `deal_won` notification is sent
- **THEN** the first member gets the mail and the entry, the second gets neither, and the answer was asked once

#### Scenario: a failing answer tells nobody {#accounts/FR-090/S2}
- **WHEN** the sender's readability answer raises
- **THEN** no channel is used, and one log line names the subject and the failure

### Requirement: `accounts/FR-091` - a product notifies by declaration, through one public interface

A product SHALL be able to deliver a notification on every declared channel
by declaring the subject, the channel and an effect, and writing only a
sender that renders the notification for one recipient. The platform SHALL
choose the recipients, apply the readability answer, render in each
recipient's language, and deliver on each of their channels, for a product
that names none of these steps. The notification SHALL be recorded in the
transaction of the action that causes it, and SHALL NOT be delivered if that
transaction rolls back (`platform/FR-021`). A sender written before this
interface, which builds and sends its own mail, SHALL keep working unchanged.

#### Scenario: a fixture product notifies with a declaration and a renderer {#accounts/FR-091/S1}
- **GIVEN** a fixture product that declares subject `report_failed` with a sender implementing only the render callback, the `:in_app` channel, and an effect on its resource's `fail` action
- **WHEN** the `fail` action runs for a report in organization O with one subscribed member
- **THEN** that member gets the rendered mail and an inbox entry, in their language, with no worker or recipient code in the fixture

#### Scenario: a rolled-back action notifies nobody {#accounts/FR-091/S2}
- **WHEN** the `fail` action of S1 runs in a transaction that rolls back
- **THEN** no mail is sent and no entry is written

#### Scenario: an older sender is unchanged {#accounts/FR-091/S3}
- **WHEN** the platform's `member_joined` notification is sent through its existing sender
- **THEN** recipients and mail content equal those before this change
