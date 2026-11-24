## ADDED Requirements

### Requirement: `coding-loop/FR-830` - one command starts a lane agent on a host with the house rules in front of the brief

`mix gatehouse.lane.start NAME --host HOST --brief FILE --model MODEL --worktree DIR` SHALL build the prompt from the text of the repository's lane rules file (default `docs/agents/lane-rules.md`, key `lane_start: [rules:]` of `.gatehouse.exs`), a blank line and the brief's text, deliver it to HOST over the ssh connection's standard input into a file, and start `claude -p` there from that file with `--model MODEL`, detached from the connection with no input, its output in a log file. The prompt SHALL NOT appear on any command line, and the command SHALL put no credential on a command line or in a file. It SHALL refuse, naming the cause and starting nothing, when the brief or the rules file is missing or empty, when the model is empty, or when DIR is not a directory on HOST. Every rule of the rules file SHALL restate a rule the `lagrange-lane-protocol` skill holds.

#### Scenario: rules, a blank line and the brief reach the host on stdin {#coding-loop/FR-830/S1}
- **GIVEN** a rules file with two lines, a brief file, and a recording `ssh` script given by `--ssh`
- **WHEN** `mix gatehouse.lane.start lane-a --host h --brief BRIEF --model m --worktree DIR` runs
- **THEN** the standard input of the first ssh call is the two rule lines, a blank line and the brief's bytes, and no argument of any ssh call holds a byte of the brief

#### Scenario: the agent starts detached with its model and log {#coding-loop/FR-830/S2}
- **GIVEN** the recording script of S1
- **WHEN** the command runs
- **THEN** the second ssh call's command names `claude -p`, `--model m`, a redirect of its output to the lane's `log`, `nohup` and no input, and the command prints the process id the script returned

#### Scenario: a missing rules file refuses before any ssh {#coding-loop/FR-830/S3}
- **GIVEN** a repository with no `docs/agents/lane-rules.md` and no `lane_start: [rules:]`
- **WHEN** the command runs
- **THEN** it exits 1 naming the path and the key, and the recording script has no call

#### Scenario: a rule the skill lacks fails the test {#coding-loop/FR-830/S4}
- **GIVEN** the shipped rules file and the shipped `lagrange-lane-protocol` skill
- **WHEN** the rules test reads each rule's marker phrase
- **THEN** every marker occurs in the skill's text

### Requirement: `coding-loop/FR-831` - each lane start is recorded with its log and report paths and listed

Each successful start SHALL append one tab separated row to `gatehouse/lanes.tsv` under the repository's common git directory with the lane name, host, model, UTC start time, process id, the log path on the host and the lane's report path on the host (the `Gatehouse.LaneReport.path/1` of DIR there). `mix gatehouse.lane.start --list` SHALL print the rows and, for each lane whose host answers, its exit code once the host's `exit` file exists. A start whose NAME already has a directory on the host SHALL be refused unless `--again` is given. An unreachable host SHALL print `unreachable` for its rows and SHALL NOT change the exit status of `--list`.

#### Scenario: the row names the host paths {#coding-loop/FR-831/S1}
- **GIVEN** a successful start on host `h` of lane `lane-a`
- **WHEN** `lanes.tsv` is read
- **THEN** it holds one row for `lane-a` with host `h`, the process id, a log path under `~/.lagrange/lanes/lane-a/` and a report path ending in `lagrange/handback.json`

#### Scenario: a second start of the same name is refused {#coding-loop/FR-831/S2}
- **GIVEN** a host whose `~/.lagrange/lanes/lane-a` exists
- **WHEN** the command runs for `lane-a` without `--again`, then with it
- **THEN** the first run exits 1 naming the directory and starts nothing, and the second starts the agent and appends a second row

#### Scenario: the list shows a finished lane's exit code {#coding-loop/FR-831/S3}
- **GIVEN** a recorded lane whose host answers that `exit` holds `0`, and another whose host does not answer
- **WHEN** `mix gatehouse.lane.start --list` runs
- **THEN** the first row ends with exit code 0, the second shows `unreachable`, and the exit status is 0
