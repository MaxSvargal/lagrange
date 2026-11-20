## MODIFIED Requirements

### Requirement: `tenancy/FR-015` — finalizing an organization's offboarding removes what it made

Finalizing an organization's offboarding (`tenancy/FR-014`) SHALL lead to the
removal of everything the organization made. That means every record of its
content, every stored object under its tenant prefix, and its workspace
directory. Its content includes runs and everything recorded about them,
conversations and their messages, plans, decision gates, designs, assets and
tags, templates and captures, the registry records of its sandboxes, domain
registrations, project labels, reply suggestions, notification preferences,
invitations, admissions and client errors.

The removal SHALL keep the organization's billing records, its de-identified
metering records (`metering/FR-029`), authorization records and operator audit
events. Each table keyed by an organization SHALL be either
removed or listed as kept with a reason. A table that is neither SHALL fail the
build.

The removal SHALL run in the background, after the finalize has committed.
Finalizing SHALL NOT wait for it, and a failure to remove SHALL NOT undo or
refuse the finalize. A removal that fails part-way SHALL be retried until it
completes, and running it again after it has completed SHALL succeed and remove
nothing more. Stored objects and the workspace SHALL be removed before the
records, so a failure leaves records that a retry can still find.

A record or object written for the organization after the removal first runs,
by work already in flight when the finalize committed, SHALL be removed by a
later pass.

Removing an organization's content SHALL NOT remove or alter any other
organization's content.

#### Scenario: finalizing removes the organization's content {#tenancy/FR-015/S1}

- **WHEN** an organization that has a project, a conversation, a run with
  transcript events, and a sandbox environment is finalized, and the removal runs
- **THEN** none of those records exists, and the same records of another
  organization are unchanged

#### Scenario: the kept records are kept {#tenancy/FR-015/S2}

- **WHEN** an organization that holds a consumption record is finalized, and the
  removal runs
- **THEN** the consumption record remains, de-identified, with its amount

#### Scenario: stored objects and the workspace go too {#tenancy/FR-015/S3}

- **WHEN** an organization with an object under its tenant prefix and a file in
  its workspace directory is finalized, and the removal runs
- **THEN** the object is not retrievable and the directory does not exist, and
  another organization's object under its own prefix is still retrievable

#### Scenario: a second removal succeeds and removes nothing more {#tenancy/FR-015/S4}

- **WHEN** the removal for a finalized organization runs again after it has
  completed
- **THEN** it succeeds, and another organization's content is unchanged

#### Scenario: finalizing does not wait on the removal {#tenancy/FR-015/S5}

- **WHEN** an organization is finalized
- **THEN** the finalize returns once the organization's row is removed, and the
  removal is queued to run afterwards
