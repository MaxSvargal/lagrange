# Registers

An orchestrator that keeps its state only in chat loses it at the next
session. Four records survive a session: decisions, holds, plan items and
standing grants. Use the loop's record where it exists; keep a file outside
the repository only as a bridge until the loop carries it.

## Decision log

- **Loop mode:** `mix lagrange.loop ledger put decision KEY TEXT` (tool
  `ledger`), at most 280 characters, never edited once written
  (`coding-loop/FR-196`). `ledger list` and `brief --orchestrator` show it
  to the next session. (advisory: the orchestrator's use of a loop tool is not scanned)
- **Lane mode bridge:** a tab-separated file outside the repository, one
  row per decision: UTC time, key, what was decided with its evidence, the
  source (best practice, a grant number, the person's answer).
- Write a row for every decision a person might question later: a grant
  used, a hold lifted, a hand step, a hotfix, a draft approved, an answer
  applied as recommended. A row names how to undo it.

## Holds

Every hold, pause, claim or deferral gets a row with its lift condition;
each cycle read the rows and lift what is due. Rules and why:
`references/holds.md`. In loop mode the hold itself carries the reason
(`pause --change C --by orchestrator --reason TEXT`).

## Plan items

- A plan written only as prose is checked by nobody: a forgotten line once
  cost a night of product work.
- **Loop mode:** plan items are loop records with a due time once
  `coding-loop/FR-876` lands (`plan add`, `plan done`, `plan list`, an
  overdue warning in the brief). Until then: `ledger put plan KEY TEXT`
  with the due time in the text, `ledger done plan KEY` when it is done.
- **Lane mode bridge:** a tab-separated file outside the repository with
  id, due UTC, kind (lane, bridge, draft, check), where it runs, status and
  what. Each wait loop of yours checks it and exits with an overdue marker
  when a due item has no started lane or a due bridge is not done; react by
  starting it at once.
- A bridge item names the change that retires it. Each effect check of a
  landing (`SKILL.md`, "Delivery and effect") is a plan item about two
  hours after the landing.

## Standing grants

A person may grant classes of acts once instead of answering each time.
Keep the pattern, never another person's grants:

- One file the person owns, read at every session start, with numbered
  grants. Each grant states the act, its limits, the words and the date it
  was given, and whether a sub-agent may use it.
- A fixed "not granted" list that no grant widens: production, credentials,
  pushing outside the named remotes, deleting unmerged work, loosening a
  guard.
- Each use is one decision log row naming the grant number; the person can
  veto any row, and the session that made it reverts it.
- A step a grant covers runs without a question; a step no grant covers
  goes to the person in the question batch with your pick, and you run it
  yourself once they say yes in chat, never by handing them a script. (advisory: a grant is read by the orchestrator, not by a gate step)
- The coded form is the steward's grants table
  (`coding-loop/FR-904`, `FR-905`); once it lands, the file is that table.
