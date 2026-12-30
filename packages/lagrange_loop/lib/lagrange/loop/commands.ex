defmodule Lagrange.Loop.Commands do
  @moduledoc """
  The one table of `mix lagrange.loop` commands (`coding-loop/FR-437`, `coding-loop/FR-009`):
  each row holds a command's usage lines with their summaries, the switches it takes,
  and whether it is an MCP tool or hidden. The task's help and refusals and
  `Lagrange.Loop.Mcp`'s tools read it.
  """
  @moduledoc tier: :internal

  @types [
    auto: :boolean,
    provider: :string,
    force: :boolean,
    started: :string,
    drafted: :string,
    base: :string,
    from: :string,
    loop: :string,
    model: :string,
    agent_cli: :string,
    dry_run: :boolean,
    unit: :boolean,
    once: :boolean,
    interval: :integer,
    note: :string,
    by: :string,
    reason: :string,
    turns: :string,
    json: :boolean,
    staging: :boolean,
    unprioritized: :boolean,
    steward: :boolean,
    land: :boolean,
    daily: :boolean,
    weekly: :boolean,
    train: :boolean,
    seats: :string,
    policy: :string,
    log: :string,
    stream: :string,
    change: :keep,
    days: :integer,
    weeks: :integer,
    rehearsals: :boolean,
    kind: :string,
    person: :string,
    state: :string,
    data: :string,
    orchestrator: :boolean,
    read_only: :boolean,
    opening: :boolean,
    check: :boolean,
    compacted: :boolean,
    context_tokens: :integer,
    since: :string,
    next: :string,
    rev: :integer,
    stale: :boolean,
    on: :string,
    by_change: :boolean,
    release: :boolean,
    hold: :string,
    out: :string,
    dir: :string,
    lifts: :string,
    repo: :string,
    actor: :string,
    default: :boolean,
    for: :string,
    critical: :boolean,
    wait: :integer,
    client: :string,
    from_start: :boolean,
    no_wait: :boolean,
    timeout: :integer,
    to: :string,
    checkouts: :string,
    cause: :string,
    runs: :string,
    branch: :string,
    units: :string,
    waste: :boolean,
    tokens: :boolean,
    gaps: :boolean,
    section: :string,
    gate_time: :boolean,
    no_edit: :boolean,
    autonomy: :boolean,
    scan: :string,
    accounts: :string,
    drafts: :string,
    disk: :string,
    disk_floor: :integer,
    seat_max_gb: :integer,
    seat_garbage_mb: :integer,
    gate_stamp: :string,
    reviews: :string,
    check_hosts: :string,
    check_key: :string,
    canary: :string,
    slo: :boolean,
    agent_share: :boolean,
    heartbeat: :string,
    roots: :string,
    quiet_hours: :integer,
    account: :string,
    user: :string,
    cwd: :string,
    flags: :string,
    remote: :string,
    copy: :string,
    mirrors: :string,
    week: :boolean,
    due: :string,
    starts: :string,
    lane: :string,
    until_event: :string,
    holder: :string,
    then: :string,
    entry: :string,
    draft: :string,
    bridge: :string,
    lift: :string,
    retired_by: :string,
    all: :boolean,
    owner: :string,
    done: :string,
    again: :string,
    operator: :string,
    file: :string,
    tool: :string,
    question: :keep,
    block: :string,
    decision: :string,
    evidence: :string,
    metric: :string,
    predict: :string,
    act: :string,
    read: :string,
    open: :boolean,
    here: :boolean,
    source: :string,
    seconds: :integer,
    trigger: :string,
    did: :string,
    match: :string,
    apply: :boolean
  ]

  @rows [
    %{
      name: "setup",
      takes: [],
      mcp: false,
      usage: [{"setup", "the loop's database and the profile's OS service unit"}]
    },
    %{
      name: "migrate",
      takes: [],
      mcp: false,
      usage: [{"migrate", "the pending loop migrations of this code"}]
    },
    %{
      name: "mcp",
      takes: [],
      mcp: false,
      usage: [{"mcp", "the loop's commands as MCP tools on standard input and output"}]
    },
    %{
      name: "doctor",
      takes: [:base, :agent_cli],
      mcp: false,
      usage: [
        {"doctor [--base REF] [--agent-cli PATH]",
         "the start checks that need no change, the agent CLI's sign-in among them"}
      ]
    },
    %{
      name: "run",
      takes: [:base, :from, :model, :loop, :agent_cli, :dry_run, :by, :no_wait, :unit],
      usage: [
        {"run CHANGE [CHANGE ...] [--base REF] [--from LOOP] [--model NAME] [--agent-cli PATH] [--no-wait]",
         "one line of changes, in order, in a slot of the limit"},
        {"run CHANGE --by orchestrator", "refused while a `hold:` in its file holds CHANGE"},
        {"run CHANGE [CHANGE ...] --unit", "starts the loop in its collected unit and returns"},
        {"run CHANGE --dry-run", "the plan and the first prompt, no agent"},
        {"run CHANGE --loop LOOP", "runs the loop the watch started, as its unit does"}
      ]
    },
    %{
      name: "status",
      takes: [:json, :section],
      usage: [
        {"status [--json | --section TITLE]",
         "this repository's runs, holds, inbox, figures, host profile and orchestrator presence, within 16 KB; --section prints one section and --json everything in full"}
      ]
    },
    %{
      name: "forecast",
      takes: [:json],
      usage: [
        {"forecast [--json]", "the kept forecast: each change's start, end, late end and reason"}
      ]
    },
    %{
      name: "log",
      takes: [:staging, :person, :repo],
      usage: [
        {"log [LOOP | RUN]", "a loop's runs, steps and verdicts"},
        {"log --person NAME", "what NAME did, with its surface and session"},
        {"log --staging [--repo NAME]", "staging deploys, failures and holds"}
      ]
    },
    %{
      name: "answer",
      takes: [:by, :agent_cli, :cause, :runs, :no_wait],
      usage: [
        {"answer RUN... TEXT [--by orchestrator | --by rule:NAME] [--agent-cli PATH] [--no-wait]",
         "records the answer to each parked task's ask; quote a TEXT of several words"},
        {"answer --cause ID TEXT [--by orchestrator]",
         "records one answer to every waiting ask of a cause"},
        {"answer --runs ID,ID,... TEXT [--by orchestrator]",
         "records one answer to each named run; exits 1 when any was refused"}
      ]
    },
    %{
      name: "deliver",
      takes: [:agent_cli],
      mcp: false,
      hidden: true,
      usage: [{"deliver RUN [--agent-cli PATH]", "delivers the recorded answers of RUN"}]
    },
    %{
      name: "after_landing",
      takes: [:base],
      mcp: false,
      hidden: true,
      usage: [
        {"after_landing [--base REF]", "runs the after-landing commands at the newest base head"}
      ]
    },
    %{
      name: "decide",
      takes: [:by, :agent_cli, :match, :dry_run, :apply],
      usage: [
        {"decide ITEM... ANSWER [--by orchestrator] [--agent-cli PATH]",
         "decides each inbox item or run's ask, once; quote an ANSWER of several words"},
        {"decide --match KIND[,KEY-GLOB] ANSWER --dry-run|--apply [--by orchestrator]",
         "settles every open item of KIND ('*' for any) whose key matches; --dry-run counts them; a waiting run's ask is left"}
      ]
    },
    %{
      name: "escalate",
      takes: [:by, :reason],
      usage: [
        {"escalate ITEM [--by orchestrator] [--reason TEXT]",
         "addresses an undecided item to the person"}
      ]
    },
    %{
      name: "withdraw",
      takes: [:reason],
      usage: [
        {"withdraw RUN [--reason TEXT]",
         "ends a waiting run with the reason and closes its ask, so the picker takes its task again"}
      ]
    },
    %{
      name: "watch",
      takes: [:base, :agent_cli, :once, :interval],
      usage: [
        {"watch [--once] [--base REF] [--interval N] [--agent-cli PATH]",
         "starts loops and plan runs as the base allows; --once reads the base once"}
      ]
    },
    %{
      name: "plan",
      takes: [
        :base,
        :model,
        :agent_cli,
        :note,
        :due,
        :starts,
        :lane,
        :bridge,
        :retired_by,
        :all,
        :rev,
        :by
      ],
      usage: [
        {"plan CHANGE [--note TEXT] [--base REF] [--model NAME] [--agent-cli PATH]",
         "runs a plan run of CHANGE now"},
        {"plan add ID --due TIME (--starts CHANGE | --lane NAME | --bridge TEXT --retired-by CHANGE) [--rev R] [--by orchestrator]",
         "a plan item: what must start by when; the watch raises it when missed"},
        {"plan done ID", "closes a plan item"},
        {"plan list [--all]", "the open plan items with their state"}
      ]
    },
    %{
      name: "roadmap",
      takes: [:json],
      usage: [{"roadmap [--json]", "the roadmap gatehouse.openspec.roadmap prints"}]
    },
    %{
      name: "approve",
      takes: [:by],
      usage: [{"approve CHANGE... [--by orchestrator]", "one approval commit"}]
    },
    %{
      name: "priority",
      takes: [:by, :rev],
      usage: [
        {"priority CHANGE N|none [--by orchestrator] [--rev R]",
         "the order of startable changes"},
        {"priority CHANGE=N|none... [--by orchestrator] [--rev R]",
         "several priorities in one commit; one bad value refuses all"}
      ]
    },
    %{
      name: "hold",
      takes: [:reason, :by],
      usage: [
        {"hold CHANGE... --reason TEXT [--by orchestrator]",
         "sets `hold:` in each change's file, in one commit; one unknown change refuses all; for a change a lane runs, take claim --branch lane/X CHANGE instead"}
      ]
    },
    %{
      name: "unhold",
      takes: [:by],
      usage: [
        {"unhold CHANGE... [--by orchestrator]",
         "removes `hold:` in one commit; the orchestrator lifts only its own"}
      ]
    },
    %{
      name: "inbox",
      takes: [:for, :critical, :wait, :client, :from_start],
      usage: [
        {"inbox [--for person|orchestrator] [--critical] [--wait N [--client NAME] [--from-start]]",
         "what waits on a decision, and on whom; --critical keeps the flow-stopping items; --wait blocks until a new item opens for one addressee"}
      ]
    },
    %{
      name: "follow",
      takes: [:timeout],
      usage: [
        {"follow CHANGE [--timeout S]",
         "prints the change's newest loop's events as they are written; exits 0 landed, 10 waiting on a person, 1 failed or stopped, 2 refused, 3 no loop, 124 timed out"}
      ]
    },
    %{
      name: "health",
      takes: [
        :log,
        :units,
        :disk,
        :disk_floor,
        :seat_max_gb,
        :seat_garbage_mb,
        :gate_stamp,
        :check_hosts,
        :check_key,
        :canary,
        :slo,
        :agent_share,
        :heartbeat,
        :mirrors,
        :reviews
      ],
      usage: [
        {"health [--log PATH] [--units DIR] [--disk PATH:PATH] [--disk-floor PERCENT] [--seat-max-gb N] [--seat-garbage-mb N] [--gate-stamp PATH] [--check-hosts HOST,HOST] [--check-key PATH] [--canary CHECKOUT:MIRROR] [--slo] [--agent-share] [--heartbeat PATH:HOST] [--mirrors DIR:DIR] [--reviews DIR]",
         "one health pass: each finding an `alert` item for the orchestrator; a person finding and an alert unread for 30 min also reach the person channel; --agent-share adds the agent session share of each workload (coding-loop/FR-1955); --seat-max-gb and --seat-garbage-mb bound each lane-gate seat's size and aborted-fetch garbage (coding-loop/FR-2242); --gate-stamp, with --check-hosts read over ssh with --check-key, holds the deployed gate scripts to the host's pin (coding-loop/FR-2134)"}
      ]
    },
    %{
      name: "drill",
      takes: [:copy],
      usage: [
        {"drill FAULT --copy DIR",
         "injects one fault of F1 to F15 into the loop copy DIR (refused unless its profile names its own user and a database no live loop uses) and records its detection and heal times against the bounds"}
      ]
    },
    %{
      name: "vitals",
      takes: [:week, :started, :drafted],
      usage: [
        {"vitals acted KEY [--started A,B] [--drafted C,D]",
         "records that the orchestrator acted on the vitals entry KEY: the changes it started and the drafts it wrote"},
        {"vitals --week",
         "the week's host and loop idle shares, MTTD, MTTR, the share healed without a person, tasks per day, hand acts and each clause of the lane-retirement condition"}
      ]
    },
    %{
      name: "sweep",
      takes: [:roots, :quiet_hours, :dry_run],
      usage: [
        {"sweep --roots DIR:DIR [--quiet-hours N] [--dry-run]",
         "drops _build and deps of quiet worktrees under the roots"}
      ]
    },
    %{
      name: "metrics",
      takes: [
        :days,
        :weeks,
        :json,
        :by_change,
        :policy,
        :waste,
        :tokens,
        :gaps,
        :gate_time,
        :no_edit,
        :autonomy,
        :scan,
        :accounts,
        :drafts
      ],
      usage: [
        {"metrics [--days N] [--json] [--policy TEXT]",
         "dependency chains, then idle, red, failed and parked time, interventions, asks, red idle minutes, untouched runs, wakes and turn figures per day"},
        {"metrics --weeks N [--json]",
         "the orchestrator's wakes per day and tokens per wake per ISO week"},
        {"metrics --by-change [--days N] [--json]",
         "turns, tools/msg, wait, refused waits and polls per change"},
        {"metrics --waste [--days N] [--scan DIR [--accounts A,B] [--drafts DIR]] [--json]",
         "the 10 coder sessions that cost most; --scan first records the transcripts under DIR of the last day"},
        {"metrics --tokens [--days N] [--gaps] [--json]",
         "calls and tokens per day, account, role and model, cache-read share, context per call, tokens per closed task and landed commit, each account's limit windows with the learned run-out forecast and its error, cache affinity, prefix breaks, the heaviest turns and the count of cost gaps, listed with --gaps"},
        {"metrics --autonomy [--days N] [--json]",
         "hand acts, stalled run hours, the share closed by the loop and recovery minutes against their targets"},
        {"metrics --gate-time [--days N] [--json]",
         "gate hours per day by class and cause, repeat hours, and the failing tests seen in the most changes"},
        {"metrics --no-edit [--days N] [--json]",
         "coder turns and those that made no edit per vitals hour"}
      ]
    },
    %{
      name: "prepared",
      takes: [:days, :json],
      usage: [
        {"prepared [--days N] [--json]",
         "what preparing a checkout cost: wall, CPU, seed hit rate"}
      ]
    },
    %{
      name: "pause",
      takes: [
        :by,
        :provider,
        :reason,
        :change,
        :lifts,
        :lift,
        :staging,
        :unprioritized,
        :steward,
        :repo,
        :until_event,
        :then,
        :lane,
        :entry,
        :draft
      ],
      usage: [
        {"pause [--by person|orchestrator --lift TEXT] [--reason TEXT]",
         "holds every start; an orchestrator's hold names its lift condition in words (or takes --until-event)"},
        {"pause --change NAME [--lifts COND] [--by orchestrator --lift TEXT] [--reason TEXT]",
         "holds one change until COND (landed:, handed_back:, at: or person:), stops the loops that run it; for a change a lane runs, take claim --branch lane/X CHANGE instead"},
        {"pause --change NAME|--lane NAME|--entry BRANCH|--draft CHANGE|--unprioritized --until-event EVENT [--then ACT] [--by orchestrator] [--reason TEXT]",
         "holds until EVENT (on-base:REF, verdict:REF:green|red, lane:NAME:done|failed, archived:CHANGE, item:KEY:closed), then ACT (requeue BRANCH, resume TARGET, lane_start PLAN)"},
        {"pause --staging [--repo NAME] [--by orchestrator] [--reason TEXT]",
         "holds staging deploys only; NAME: the steward's checkout of it"},
        {"pause --unprioritized [--by orchestrator --lift TEXT] [--reason TEXT]",
         "holds the starts of changes with no priority"},
        {"pause --steward [--repo NAME] [--by orchestrator] [--reason TEXT]",
         "the steward takes no action while held"},
        {"pause --provider NAME [--by person|orchestrator] [--reason TEXT]",
         "no new turn starts on one provider; its running turns complete"}
      ]
    },
    %{
      name: "resume",
      takes: [
        :by,
        :provider,
        :reason,
        :change,
        :staging,
        :unprioritized,
        :stream,
        :steward,
        :repo,
        :lane,
        :entry,
        :draft
      ],
      usage: [
        {"resume [--by orchestrator] [--reason TEXT]",
         "lifts the hold; every resume form takes --reason, kept on the lift"},
        {"resume --lane NAME|--entry BRANCH|--draft CHANGE [--by orchestrator]",
         "lifts the holds of that lane, queued entry or draft"},
        {"resume --staging [--repo NAME] [--by orchestrator]", "staging deploys only"},
        {"resume --provider NAME [--by person|orchestrator]",
         "lets turns start on the provider again"},
        {"resume --unprioritized [--by orchestrator]", "starts only changes with a priority"},
        {"resume --steward [--repo NAME] [--by orchestrator]",
         "the steward takes no action while held"},
        {"resume --stream NAME [--by orchestrator]",
         "lifts the hold of a stream over its cost ceiling"},
        {"resume --change NAME [--change NAME]... [--by orchestrator]",
         "lifts the hold of each --change given, hands a failed or stalled one back to the watch"}
      ]
    },
    %{
      name: "stop",
      takes: [:loop, :by, :reason, :release, :hold],
      usage: [
        {"stop --loop ID [--by orchestrator] [--reason TEXT] [--release] [--hold CHANGE]",
         "stops one loop's run, keeps its work"}
      ]
    },
    %{
      name: "deploy",
      takes: [:staging, :base, :by],
      usage: [
        {"deploy --staging [--base REF] [--by orchestrator]",
         "the stable base head to staging now, skipping only the quiet window"}
      ]
    },
    %{
      name: "push",
      takes: [:question, :block],
      usage: [
        {"push [--question TEXT]... [--block TEXT]",
         "the orchestrator's one push: its questions or block batched with every open person item; with neither it sends nothing and records push_skipped"}
      ]
    },
    %{
      name: "digest",
      takes: [:json],
      usage: [
        {"digest [--json]",
         "one read for the person: the check-in with its cursor left in place, the last vitals entry, the open plan items, the approved queue, the claimed changes and the estimates to a green base and to staging"}
      ]
    },
    %{
      name: "checkin",
      takes: [:since, :json, :mirrors],
      usage: [
        {"checkin [--since TIME] [--json] [--mirrors DIR:DIR]",
         "one read-only check-in: load, loops ended since the last one, slot and seat holders, green against main, stalled runs"}
      ]
    },
    %{
      name: "limits",
      takes: [:by, :turns, :rev],
      usage: [
        {"limits [--turns N|none [--rev R]] [--by orchestrator]",
         "the most loops that run at once"},
        {"limits PROVIDER N [--by person|orchestrator]",
         "the turns at once on one provider, up to its lanes_max"}
      ]
    },
    %{
      name: "gc",
      takes: [:base, :dry_run, :rehearsals],
      usage: [
        {"gc [--dry-run] [--base REF]", "removes what ended runs left behind"},
        {"gc --rehearsals [--dry-run]", "removes the rows rehearsals left in the database"}
      ]
    },
    %{
      name: "react",
      takes: [],
      usage: [{"react", "acts on the host's new verdict rows, then checks for an idle red"}]
    },
    %{
      name: "steward",
      takes: [:check, :dry_run, :policy, :log, :checkouts, :units, :land, :repo],
      usage: [
        {"steward --check",
         "exit 0 when the steward is not held, 1 when held (prints who and why), 255 when the holds cannot be read; the unit's ExecCondition"},
        {"steward --land [--repo NAME] [--policy PATH] [--checkouts DIR]",
         "lands the finished lanes of one repository of the policy and passes nothing; may take hours; one landing of a repository at a time"},
        {"steward [--dry-run] [--policy PATH] [--log PATH] [--checkouts DIR] [--units DIR]",
         "one pass per repository its policy file names, in its checkout beside this one or in DIR; --dry-run records what it would do and runs nothing; --units names the health probe's directory, whose killed lanes it starts again; --no-land leaves the landing to steward --land"}
      ]
    },
    %{
      name: "review",
      takes: [:daily, :weekly, :train, :base, :dir, :seats],
      usage: [
        {"review --train [--base REF] [--dir DIR]",
         "one read-only review of what landed on REF (default main) since the last one, as the watch starts it when main moves: a fix run or an inbox item per blocking finding, recorded as a train_reviewed event (coding-loop/FR-12247)"},
        {"review --daily|--weekly [--dir DIR] [--seats GLOB:GLOB]",
         "one reviewer session over the figures of the day or the reports of the week: the report under DIR (default the host's reviews directory), the lane seats of GLOB read for a stale index.lock, at most 2 or 3 drafts on the branch review/KIND-DATE, one inbox item for the orchestrator (coding-loop/FR-1906, coding-loop/FR-1907)"}
      ]
    },
    %{
      name: "claim",
      takes: [:branch, :auto],
      usage: [
        {"claim CHANGE...",
         "keeps the loop off each CHANGE for this branch; one refusal takes none"},
        {"claim --branch NAME CHANGE...",
         "keeps the loop off CHANGE for branch NAME, from any checkout"},
        {"claim --branch NAME",
         "as above, for the changes the host's lane queue names on the row of NAME"},
        {"claim --auto --branch NAME CHANGE...",
         "after a commit: takes CHANGE when free, refreshes NAME's claim, and reports another holder once without taking"}
      ]
    },
    %{
      name: "release",
      takes: [:force, :branch, :holder],
      usage: [
        {"release CHANGE...",
         "drops this branch's claim on each CHANGE; one held by another stays and is named"},
        {"release --force CHANGE...",
         "drops the claim on CHANGE whoever holds it, but a freeze/ holder's"},
        {"release --holder NAME", "drops every claim held by branch NAME, on any host"},
        {"release --branch NAME CHANGE...",
         "drops branch NAME's claim on CHANGE, made on any host"}
      ]
    },
    %{
      name: "record_turn",
      takes: [],
      usage: [
        {"record_turn TRANSCRIPT|- NAME",
         "a CLI transcript as test/fixtures/loop/turns/NAME.jsonl"}
      ]
    },
    %{
      name: "rehearse",
      takes: [:agent_cli, :model, :on, :stale],
      usage: [
        {"rehearse CHANGE... [--model NAME] [--agent-cli PATH]",
         "one real turn on a scratch repo, as each CHANGE's rehearsal.txt"},
        {"rehearse --stale [--model NAME] [--agent-cli PATH]",
         "one turn for every open change whose rehearsal names another lib tree"},
        {"rehearse CHANGE... --on HOST",
         "the same on the loop host HOST names; the record returns as a lane commit"}
      ]
    },
    %{
      name: "strategy",
      takes: [:operator, :file, :tool],
      usage: [
        {"strategy set --file PATH [--operator NAME] [--tool NAME]",
         "writes the operator's next strategy revision: goals with metric, target and date, the priority of products and streams, the bets and the figures it read; a priority that differs from another operator's on one product opens strategy_conflict:PRODUCT for the person"},
        {"strategy show [--operator NAME]", "the newest strategy revision of each operator"}
      ]
    },
    %{
      name: "directive",
      takes: [:owner, :done, :again],
      usage: [
        {"directive add KEY TEXT --owner CHANGE --done TEXT",
         "records a steering instruction of the person with its owner change and done criterion; a repeat of an open one raises its count and opens the item directive:KEY"},
        {"directive add --again KEY", "counts one more arrival of the open directive KEY"},
        {"directive done KEY", "closes the directive KEY"},
        {"directive list", "the directives and their states"}
      ]
    },
    %{
      name: "direction",
      takes: [
        :to,
        :decision,
        :reason,
        :done,
        :evidence,
        :metric,
        :predict,
        :source,
        :act,
        :tool,
        :operator,
        :read,
        :open,
        :policy
      ],
      usage: [
        {"direction send [--to orchestrator] --decision TEXT --reason TEXT --done TEXT --evidence TEXT --metric NAME [--predict \"OP VALUE\"] [--source SOURCE] [--act VERB] [--tool NAME] [--operator NAME] [--policy PATH]",
         "opens a direction to the orchestrator: a decision with its reason, done criterion, the evidence to return and the metric it moves"},
        {"direction close ID --evidence TEXT --read REFS",
         "closes a direction with the evidence and the records read, recording direction_closed"},
        {"direction refuse ID --reason TEXT", "refuses a direction, recording direction_closed"},
        {"direction revert ID [--operator NAME]", "records the operator's revert of a direction"},
        {"direction list [--open] [--operator NAME]", "the directions and their states"}
      ]
    },
    %{
      name: "fleet",
      takes: [:operator, :here, :json],
      usage: [
        {"fleet [--operator NAME] [--here] [--json]",
         "one row per product of the operator on each loop host of the fleet file: digest, forecast, alerts, drift, waste, weekly figures and open decisions; a host that does not answer gives a row per product naming it; --here builds this checkout's row"}
      ]
    },
    %{
      name: "strategist",
      takes: [:operator, :seconds, :trigger, :read, :did],
      usage: [
        {"strategist wait [--operator NAME] [--seconds N]",
         "polls fleet every 60 s until a trigger newer than the operator's last pass shows (a red base, a host_idle, drift:, directive: or alert item, a product with no ledger entry for a window) or the time passes, and prints the triggers"},
        {"strategist record [--operator NAME] --trigger T --read REFS [--did REFS]",
         "writes the pass's strategy_pass entry: its trigger, the records it read and the acts it took; refused with no trigger or no --read"},
        {"strategist coach [--operator NAME]",
         "sends each orchestrator holding a cause open in two or more of the operator's products one direction naming the owner, the product whose item opened first; once per cause and product"}
      ]
    },
    %{
      name: "ledger",
      takes: [:by, :rev, :state, :data, :kind, :person, :days, :json],
      usage: [
        {"ledger put KIND KEY TEXT [--state S] [--data JSON] [--rev R] [--by orchestrator]",
         "an orchestrator ledger entry"},
        {"ledger done KIND KEY [--by orchestrator]",
         "moves an entry to its kind's closing state"},
        {"ledger list [--kind K] [--person NAME]", "the ledger's entries"},
        {"ledger repeats [--days N] [--json]",
         "the orchestrator's repeated decision shapes, read-only"}
      ]
    },
    %{
      name: "brief",
      takes: [:orchestrator, :base, :json, :read_only, :opening],
      usage: [
        {"brief --orchestrator [--opening] [--json] [--read-only] [--base REF]",
         "the one picture every orchestrator client reads; --opening adds hosts, metrics, observations, proposals, questions and unfinished work"}
      ]
    },
    %{
      name: "handoff",
      takes: [:base, :check, :compacted, :context_tokens, :since, :reason, :next],
      usage: [
        {"handoff --check [--compacted] [--context-tokens N] [--since TIME] [--base REF]",
         "is a hand-off due"},
        {"handoff --reason R --next TEXT [--base REF]",
         "hands this client off to a fresh session"}
      ]
    },
    %{
      name: "window",
      takes: [:base, :check, :compacted, :context_tokens, :note],
      usage: [
        {"window open|close [--note TEXT] [--context-tokens N] [--base REF]",
         "opens or reviews and closes a window"},
        {"window --check [--compacted] [--context-tokens N] [--base REF]", "is the window due"}
      ]
    },
    %{
      name: "reap",
      takes: [:loop],
      usage: [
        {"reap --loop RUN", "ends the processes RUN's turns left under a pool user"}
      ]
    },
    %{
      name: "sessions",
      takes: [:kind, :account, :user, :cwd, :model, :log, :flags],
      usage: [
        {"sessions [add ID --kind lane --account DIR --cwd DIR --model M --log FILE [--user U] [--flags=TEXT]]",
         "the agent sessions the loop records and resumes after a usage limit"}
      ]
    },
    %{
      name: "state",
      takes: [:dir],
      usage: [
        {"state classes", "the classes of orchestration state"},
        {"state check", "the check of the state's writers"},
        {"state memory --dir PATH", "the project facts in a memory directory, with their homes"}
      ]
    },
    %{
      name: "view",
      takes: [:out, :dir, :check, :repo, :actor],
      usage: [
        {"view decisions|queue [--out PATH] [--repo NAME] [--actor ACTOR]",
         "renders a view file of the ledger"},
        {"view --check [--dir DIR]", "reports a view file edited by hand"}
      ]
    },
    %{
      name: "import",
      takes: [],
      usage: [{"import decisions PATH", "imports a decision log file into the ledger once"}]
    },
    %{
      name: "hosts",
      takes: [:json, :dir, :default],
      usage: [
        {"hosts [--json]", "the person's loop hosts of this product"},
        {"hosts add NAME SSH_TARGET --dir PATH [--default]", "adds a loop host"},
        {"hosts check [NAME] [--json]", "checks a loop host"},
        {"hosts remove NAME", "removes a loop host"}
      ]
    },
    %{
      name: "raise",
      takes: [:base, :to],
      usage: [
        {"raise DEP [--to SHA] [--base REF]",
         "a lane that raises this checkout's pin of DEP and hands it on when green"}
      ]
    },
    %{
      name: "deps_drift",
      takes: [:base, :remote],
      usage: [
        {"deps_drift [--remote NAME] [--base REF]",
         "a lane for each dependency bump the base needs, pushed green or red"}
      ]
    },
    %{
      name: "help",
      takes: [],
      mcp: false,
      usage: [{"help [COMMAND]", "the usage lines of one command, or of every command"}]
    }
  ]

  @doc "Every row."
  @spec all() :: [map()]
  def all, do: @rows

  @doc "The row named `name`, or `nil`."
  @spec get(term()) :: map() | nil
  def get(name), do: Enum.find(@rows, &(&1.name == name))

  @doc "The switch types `OptionParser` parses with."
  @spec types() :: keyword()
  def types, do: @types

  @doc "The rows a person sees."
  @spec listed() :: [map()]
  def listed, do: Enum.reject(@rows, &Map.get(&1, :hidden, false))

  @doc "The rows served as MCP tools."
  @spec tools() :: [map()]
  def tools, do: Enum.filter(@rows, &Map.get(&1, :mcp, true))

  @doc "The usage block of the task's moduledoc."
  @spec usage_block() :: String.t()
  def usage_block, do: usage_block(listed())

  defp usage_block(rows) do
    lines =
      for row <- rows,
          {text, summary} <- row.usage,
          do: {"mix lagrange.loop " <> text, summary}

    width = lines |> Enum.map(&String.length(elem(&1, 0))) |> Enum.max()

    Enum.map_join(lines, "\n", fn {text, summary} ->
      "    " <> String.pad_trailing(text, width) <> "  # " <> summary
    end)
  end

  @doc "The usage lines of the command `name`, else of every command."
  @spec help(String.t() | nil) :: String.t()
  def help(name), do: usage_block(List.wrap(get(name) || listed()))

  @doc "The one line an unknown command prints."
  @spec usage() :: String.t()
  def usage do
    "usage: mix lagrange.loop " <>
      Enum.map_join(listed(), " | ", fn row -> Enum.map_join(row.usage, " | ", &elem(&1, 0)) end)
  end

  @doc "A tool's description: its usage lines with their summaries."
  @spec description(map()) :: String.t()
  def description(row),
    do:
      Enum.map_join(row.usage, "\n", fn {text, summary} ->
        "mix lagrange.loop #{text}: #{summary}"
      end)
end
