# Peer orchestrators

Several orchestrators may drive one product or share the platform: other
Claude Code sessions, Codex, Cursor. They do not share your workspace, your
file of standing grants or your memory. They know what the repository and
your brief tell them, and nothing else.

## A new peer, before its first task

1. Send it the product's operations doc (the file its `CLAUDE.md` names for
   production and hotfixes) and its gates doc.
2. Name in the brief each standing grant of the person that covers its task,
   with the grant's words and date: hotfixes skip checks, the pushes and
   deploys it may make, the accounts it holds.
3. Give it the route, not only the goal: the exact command for the deploy,
   the push or the gate, and the stalls it will meet (a host key prompt, a
   missing env file) with their fixes. A hotfix lands with
   `mix gatehouse.hotfix.land` from its branch (`--dry-run` first, a `main` that moved is merged and proved again).

## A peer that stalls

- Answer from the operations doc. When the doc lacks the answer, write it
  there in the same turn, commit it, and point the peer at it. A grant that
  lives only in one orchestrator's workspace is a gap: copy what peers act
  on into the product's doc.
- A peer that asks the person something a grant already settles: answer it
  yourself, quoting the grant, and add the grant to the doc.
- A peer that runs checks the person waived: stop it, quote the waiver, give
  the route.

## Work on a loop host

Work on a loop host starts through its loops or a lane gate, never as a
script or an agent session in a person's login shell: login sessions there
are weighed and capped below the gate units (`deployment/FR-1941`). Tell a
peer that runs drafts or tests by hand on the host to move them into a loop
task or a gate; a slow login session there is the cap working.

## What stays the person's

You copy a grant's words; you do not widen them. An escalation item stays
the person's whoever raises it.
