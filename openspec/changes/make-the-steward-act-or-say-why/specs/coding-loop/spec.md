## ADDED Requirements

### Requirement: `coding-loop/FR-1612` - an entry the host cannot run is refused when the policy loads

The steward SHALL read, once per pass, the verbs its actions module names as lacking on the host, with their reasons. A policy entry whose action needs a lacking verb (an `answer` with `options:` and no `answer:` needs `choose`) SHALL take no trigger, run no verb and write no decision row or stream row. Its refusal SHALL be one digest entry a day naming the entry, the verb and the reason, and every shadow pass SHALL list it. The other entries of the policy SHALL act as before.

#### Scenario: an options answer on a host with no model runner is refused, a rule answer acts {#coding-loop/FR-1612/S1}
- **GIVEN** a policy with an `answer` entry listing `options:` and another `answer` entry with `answer: "split"` for a second kind of ask, actions that lack `choose`, and one ask row of each kind
- **WHEN** two passes run
- **THEN** no `choose` is called, the first entry's ask gets no decision row, the second ask is answered `split` once, and the digest holds one `refused` entry naming the first entry and the reason

#### Scenario: the host's actions lack the model runner {#coding-loop/FR-1612/S2}
- **GIVEN** `Lagrange.Loop.Steward.HostActions`
- **WHEN** its lacking verbs are read, and a shadow pass runs over a policy with an `options:` answer entry
- **THEN** they are `choose` alone, with the text its stub returns, and the shadow pass lists the entry as refused

### Requirement: `coding-loop/FR-1613` - an entry that keeps failing backs off

When one entry's action fails with the same reason on three distinct triggers in a row, the steward SHALL take no trigger of that entry for 15 minutes, and after each probe that fails with the same reason for twice the previous time, up to 16 hours, with one digest entry naming the entry and the reason. A success, or a failure with another reason, SHALL end the backoff. Triggers of other entries SHALL act as before.

#### Scenario: three failures with one reason stop the fourth trigger until the backoff ends {#coding-loop/FR-1613/S1}
- **GIVEN** a `rerun` entry whose verb fails with the same reason and four classified rows of four commits
- **WHEN** a pass runs, then a pass 10 minutes later, then a pass 16 minutes after the first
- **THEN** the first pass tries three rows and not the fourth, the second tries none, the third tries one, and the digest holds one `backoff` entry naming the reason

### Requirement: `coding-loop/FR-1614` - every repository of the stream has a pass or a reason

After its passes, a steward run SHALL add one digest entry a day to the home repository's digest for each repository whose rows the stream holds, the steward's own rows aside, and that no policy entry names, naming the repository.

#### Scenario: rows of a repository the policy does not name are reported once {#coding-loop/FR-1614/S1}
- **GIVEN** a policy naming only repository `alpha`, and stream rows of `alpha` and of `gamma`
- **WHEN** two runs pass on one day
- **THEN** the home digest holds one `no entry` entry naming `gamma`, and `alpha`'s rows are passed as before

### Requirement: `coding-loop/FR-1615` - a pass refuses up front when it cannot write its audit

Before it reads the policy, a steward run that is not a shadow SHALL check that it can write the decision log, the state file and the verdict stream. When it cannot write one, it SHALL decide nothing, call no verb and write no row, and `mix lagrange.loop steward` SHALL print the path and exit 1.

#### Scenario: a decision log the account cannot write stops the run before it decides {#coding-loop/FR-1615/S1}
- **GIVEN** a policy that allows an answer, an ask row, and a decision log in a directory the account cannot write
- **WHEN** a steward run starts
- **THEN** its only result is the audit error naming the log's path, no verb is called, and the stream holds no steward row
