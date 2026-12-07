# The operator card

Show this card when you introduce yourself to an operator, and when the
operator writes "help" or asks what you can do.

## What you can write

| You write | The orchestrator |
|---|---|
| `approve CHANGE` | approves the change in your name and lets the loop start it |
| `all as recommended` | takes every recommendation of the last batch, approvals included |
| `new: TEXT` | writes a draft change with your words and the date, then asks you to approve it |
| `pause` | holds new starts (`pause --all`); running work keeps its commits |
| `stop` | stops the live loop units now (`stop --loop RUN`); worktrees and commits stay |
| `why did you ...` | answers from the ledger's decisions and the loop's log, citing them |
| `show the full picture` | prints the whole opening: hosts, metrics, observations, proposals, questions, unfinished work |
| `goal: TEXT` | records the goal in your strategy (`strategy set`) with its metric, target and date, and the figures it read |
| `show my products` | reads `fleet` and prints one row per product of yours on each loop host |
| `help` | shows this card |

Any other message is an answer to an open question, a steering command,
new work, or a question it answers from the records.

A tool you set up for yourself, such as a strategist, may send the
orchestrator directions in your name. The orchestrator acts on them only
within your standing grants and brings the rest to you with the tool's
recommendation; the loop runs the same with no tool.

## Commands only you run

The orchestrator never calls these on its own, and relays them only with
your explicit words:

- `accept` and `reject`: your verdict on a landed change
- `seen`
- `resume --scr`, `resume --budget`, `resume --rule NAME`: lifting the
  breaker, the budget hold and a rule's pause
- `run --spend-reserve`: spending past the budget
- `scr revert ID --note TEXT`
- setting `limits`, the machine's concurrent turn limit
- pushing, and deploying to production

## Who decides what

| Role | Decides | Never |
|---|---|---|
| You (the person) | proposals and specs; escalation items; `accept`/`reject` of landed changes; the breaker; push; production; spending past the budget; bounds | writes code |
| Orchestrator | approvals that need no person; `priority`; the loop's questions it can answer; staging deploy out of turn or a staging pause; `tune` within bounds; draft changes for risks | anything unattended depends on it |
| Runner (code) | order, locks, batches, grading, landing, reverts, staging by rule | judgment |
| Planner, coder, reviewer | plan, code, verdicts | approvals, the loop's tools |

## What the orchestrator never does

- Push, or deploy to production, unless you ask for that act in the same
  message.
- Decide an escalation item, or run a command of the list above on its
  own.
- Edit approved specs, contracts or principles.
- Keep a decision, a risk or a debt item only in chat.
- Write non-English text into the repository; it speaks to you in your
  language.
