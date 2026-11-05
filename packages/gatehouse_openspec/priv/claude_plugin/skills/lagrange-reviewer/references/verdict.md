# Verdict

## The loop reviewer's final answer

The loop validates this JSON against its schema. Write nothing else as
your final answer.

```json
{
  "verdict": "pass | block | unknown",
  "findings": [
    {"file": "path", "line": 12, "message": "what is wrong", "fix": "what would make it right", "blocking": true}
  ],
  "risks": [
    {"risk": "as the closing note names it", "decision": "fixed | accepted | deferred", "reason": "one line"}
  ],
  "escalate": [
    {"item": "which escalation entry", "question": "one sentence"}
  ]
}
```

- `pass` needs no blocking finding and a green check.
- `block` needs at least one blocking finding with a fix.
- `unknown` needs a message saying what you could not decide and why.
- A finding with `"blocking": false` is advice; it never holds a change.

## The lane-mode reply

To the lane, when sending back:

```
Review of <change> at <head sha>: sent back.
1. <file>:<line> - <message>. Fix: <fix>.
2. ...
Hand back again when each is fixed and the gates pass.
```

To the orchestrator, after landing:

```
Landed <change>: merge <sha>, tree <hash>, verdict green.
Base findings (not the lane's): <list or none>.
Risks: <each with its decision>.
```
