# Triage states

The skills speak in terms of five canonical triage roles. This repo has no label
vocabulary — work is tracked as OpenSpec changes, and a change's state lives in its
`.openspec.yaml`. This file maps the roles onto that state.

| Role in mattpocock/skills | State here                                                                 | Meaning                                            |
| ------------------------- | -------------------------------------------------------------------------- | -------------------------------------------------- |
| `needs-triage`            | `status: draft`                                                             | Proposed, not yet approved                          |
| `needs-info`              | An open question in `openspec/questions/` whose `change:` names it, or an open SCR under `openspec/changes/<id>/scr/` | Blocked on a human decision                        |
| `ready-for-agent`         | `status: approved` **and** `autonomy: unattended`                           | Fully specified, safe for an unattended agent       |
| `ready-for-human`         | `status: approved` **and** `autonomy: attended` or `human-authored`         | Requires a human in the loop                        |
| `wontfix`                 | Draft deleted; rejection recorded as an answered question                   | Decided against                                     |

`status: in-progress` is also how another session finds out you are in these
files. Set it when you start, not when you finish —
[baseline-and-collisions.md](baseline-and-collisions.md) explains what a missing
one costs.

## Applying a state

There are no labels to add or remove. Edit `.openspec.yaml`:

```yaml
status: draft | approved | in-progress | verified | archived
autonomy: unattended | attended | human-authored
blast_radius: contained | coupled | critical
```

## `autonomy` is derived, not chosen

`openspec/config.yaml` maps blast radius to autonomy, and the mapping is **not advisory**:

| Radius     | Examples                                                        | Autonomy       |
| ---------- | --------------------------------------------------------------- | -------------- |
| contained  | template gallery, editor UI, docs, CLI flags                     | unattended     |
| coupled    | generation pipeline, preview, deploy, public API shape           | attended       |
| critical   | tenant context, sandbox boundaries, credentials, billing, offboarding | human-authored (Principle X) |

So a skill cannot mark a change `ready-for-agent` by preference. It reads
`blast_radius`, and anything above `contained` is `ready-for-human`.

## `wontfix`

OpenSpec has no rejected state, and archiving is barred for a change that never verified.
`openspec/questions/README.md` carries the procedure under "Deciding against a change":
delete `openspec/changes/<change-id>/`, then open an answered question recording the
decision, with `change: backlog` and an `Applied to` section naming the deleted change id. (unenforced)

A decision that lands in no artifact exists only in someone's memory, which is why the
deletion alone is not the record.
