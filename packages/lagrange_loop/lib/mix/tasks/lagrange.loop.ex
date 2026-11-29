defmodule Mix.Tasks.Lagrange.Loop do
  use Boundary, classify_to: Lagrange.Loop
  @shortdoc "Runs an OpenSpec change through the coding loop"
  @moduledoc """
  Runs a product's OpenSpec change through the coding loop.

      mix lagrange.loop setup                     # the loop's database and the profile's OS service unit
      mix lagrange.loop mcp                       # the loop's commands as MCP tools on standard input and output
      mix lagrange.loop run CHANGE [CHANGE ...]   # one line of changes, in order
      mix lagrange.loop run CHANGE --dry-run      # the plan and the first prompt, no agent
      mix lagrange.loop status [--json]           # this repository's runs, figures and host profile
      mix lagrange.loop log [LOOP]                # a loop's runs, steps and verdicts
      mix lagrange.loop log --person NAME         # what NAME did, with its surface and session
      mix lagrange.loop answer RUN TEXT [--by orchestrator | --by rule:NAME]  # records the answer to a parked task's ask
      mix lagrange.loop decide ITEM ANSWER [--by orchestrator]  # decides an inbox item or a run's ask, once
      mix lagrange.loop escalate ITEM             # addresses an undecided item to the person
      mix lagrange.loop watch [--once]            # starts loops and plan runs as the base allows
      mix lagrange.loop plan CHANGE [--note TEXT] # runs a plan run of CHANGE now
      mix lagrange.loop roadmap [--json]          # the roadmap gatehouse.openspec.roadmap prints
      mix lagrange.loop approve CHANGE... [--by orchestrator]  # one approval commit
      mix lagrange.loop priority CHANGE N|none [--by orchestrator] [--rev R]
      mix lagrange.loop inbox                     # what waits on a decision, and on whom
      mix lagrange.loop inbox --for orchestrator --wait 600  # blocks until a new item opens for one addressee
      mix lagrange.loop metrics [--days N] [--json]  # dependency chains, then idle, red, failed and parked time, interventions, asks, red idle minutes, untouched runs, wakes and turn figures per day
      mix lagrange.loop metrics --weeks N [--json]   # the orchestrator's wakes per day and tokens per wake per ISO week
      mix lagrange.loop metrics --by-change [--days N] [--json]  # turns, tools/msg, wait, refused waits and polls per change
      mix lagrange.loop prepared [--days N] [--json]  # what preparing a checkout cost: wall, CPU, seed hit rate
      mix lagrange.loop pause [--reason TEXT]     # holds every start
      mix lagrange.loop pause --change NAME [--lifts COND] [--by orchestrator] [--reason TEXT]  # holds one change, stops the loops that run it
      mix lagrange.loop stop --loop ID [--by orchestrator] [--reason TEXT] [--release] [--hold CHANGE]  # stops one loop's run, keeps its work
      mix lagrange.loop resume                    # lifts the hold
      mix lagrange.loop deploy --staging [--by orchestrator]  # the stable base head to staging now, skipping only the quiet window
      mix lagrange.loop pause --staging [--by orchestrator] [--reason TEXT]
      mix lagrange.loop resume --staging [--by orchestrator]  # staging deploys only
      mix lagrange.loop pause --unprioritized [--by orchestrator] [--reason TEXT]
      mix lagrange.loop resume --unprioritized [--by orchestrator]  # starts only changes with a priority
      mix lagrange.loop pause --steward [--by orchestrator] [--reason TEXT]
      mix lagrange.loop resume --steward [--by orchestrator]  # the steward takes no action while held
      mix lagrange.loop resume --stream NAME [--by orchestrator]  # lifts the hold of a stream over its cost ceiling
      mix lagrange.loop resume --change NAME [--by orchestrator]  # lifts the hold of a change, hands a failed or stalled change back to the watch
      mix lagrange.loop log --staging             # staging deploys, failures and holds
      mix lagrange.loop limits [--turns N|none [--rev R]] # the most loops that run at once
      mix lagrange.loop gc [--dry-run]            # removes what ended runs left behind
      mix lagrange.loop react                     # acts on the host's new verdict rows, then checks for an idle red
      mix lagrange.loop steward --check  # exit 0 when the steward is not held, 1 when held (prints who and why), 255 when the holds cannot be read; the unit's ExecCondition
      mix lagrange.loop steward [--dry-run] [--policy PATH] [--log PATH]  # one pass of the steward over its policy file; --dry-run records what it would do and runs nothing
      mix lagrange.loop gc --rehearsals [--dry-run]  # removes the rows rehearsals left in the database
      mix lagrange.loop claim CHANGE              # keeps the loop off CHANGE for this branch
      mix lagrange.loop release CHANGE            # drops this branch's claim on CHANGE
      mix lagrange.loop release --force CHANGE    # drops the claim on CHANGE whoever holds it
      mix lagrange.loop record_turn TRANSCRIPT|- NAME  # a CLI transcript as test/fixtures/loop/turns/NAME.jsonl
      mix lagrange.loop rehearse CHANGE... [--model NAME]  # one real turn on a scratch repo, as each CHANGE's rehearsal.txt
      mix lagrange.loop rehearse --stale          # one turn for every change the loop.rehearsal step would reject (config :lagrange_loop, :rehearsal_pending), else every open change whose rehearsal names another lib tree
      mix lagrange.loop rehearse CHANGE... --on HOST  # the same on the loop host HOST names; the record returns as a lane commit
      mix lagrange.loop ledger put KIND KEY TEXT [--state S] [--data JSON] [--rev R]  # an orchestrator ledger entry
      mix lagrange.loop ledger done KIND KEY      # moves an entry to its kind's closing state
      mix lagrange.loop ledger list [--kind K] [--person NAME]
      mix lagrange.loop ledger repeats [--days N] [--json]  # the orchestrator's repeated decision shapes, read-only
      mix lagrange.loop brief --orchestrator [--opening] [--json] [--read-only]  # the one picture every orchestrator client reads
      mix lagrange.loop handoff --check [--compacted] [--context-tokens N] [--since TIME]  # is a hand-off due
      mix lagrange.loop handoff --reason R --next TEXT  # hands this client off to a fresh session
      mix lagrange.loop window open|close [--note TEXT] [--context-tokens N]  # opens or reviews and closes a window
      mix lagrange.loop window --check [--compacted] [--context-tokens N]  # is the window due
      mix lagrange.loop state classes | state check  # the classes of orchestration state
      mix lagrange.loop state memory --dir PATH   # the project facts in a memory directory, with their homes
      mix lagrange.loop view decisions|queue [--out PATH] [--repo NAME] [--actor ACTOR]  # renders a view file of the ledger
      mix lagrange.loop view --check [--dir DIR]  # reports a view file edited by hand
      mix lagrange.loop import decisions PATH     # imports a decision log file into the ledger once
      mix lagrange.loop reap --loop RUN           # ends the processes RUN's turns left under a pool user
      mix lagrange.loop hosts [--json] | hosts add NAME SSH_TARGET --dir PATH [--default] | hosts check [NAME] [--json] | hosts remove NAME  # the person's loop hosts of this product
      mix lagrange.loop raise DEP [--to SHA]      # a lane that raises this checkout's pin of DEP and hands it on when green

  `watch` reads the base every `loop: [interval:]` seconds (`--interval`
  overrides); `--once` reads it once and runs what it starts to the end.
  `run` takes `--base REF`, `--from LOOP` (continue on that loop's
  branches), `--model NAME` (a model the settings name) and `--agent-cli
  PATH` (the agent CLI, default `claude`); `--loop LOOP` runs the loop the
  watch started, as its unit does. It exits 0 converged, 10
  waiting on a person, 12 stalled, 16 refused for gaming, 20 harness
  fault, and 1 when it refuses to start.

  `raise DEP` (`platform/FR-317`) moves the checkout's pin of the git
  dependency DEP to its target, the `green` of DEP's mirror, else its
  `main`, or `--to SHA`, in the lane `lane/pin-DEP-SHORT`, and hands a green
  lane to the `land: [intake:]` prefix of the mirror, else to the land
  queue. The estate's raise mode of a pin decides who starts it:
  `after_green_main` the watch, once the target moves past the pin
  (`coding-loop/FR-625`), `manual` only this command. A red raise keeps the
  old pin and one `pin-raise:DEP` item naming the target, the failed step
  and its last lines; the watch does not try that target again. Retry it,
  once fixed, with `mix lagrange.loop raise DEP --to SHA`; a green raise
  closes the item.

  Every command first reads the host profile (`coding-loop/FR-140`), the
  file `LAGRANGE_LOOP_HOST` names or `$XDG_CONFIG_HOME/lagrange/loop_host.exs`,
  and refuses on a key a host may not set. The database is
  `LAGRANGE_LOOP_DATABASE_URL`, else the profile's `database`, else an
  `ecto://localhost/lagrange_loop` that exists and answers, else the loop's own
  Postgres, which `setup` starts from `priv/compose.yaml` (`coding-loop/FR-758`).

  `answer`, `release --force`, `pause`, `resume`, `stop` and `run` without
  `--loop` or `--dry-run` each record an `intervention` event that
  `metrics` counts (`coding-loop/FR-275`); `stop` records it only once the
  loop's unit is confirmed stopped. `answer --by rule:NAME` is a rule's
  answer, not an intervention: the watch's one `resume` of a run parked on
  an orphan ask is recorded as `rule:orphaned` (`coding-loop/FR-381`), and
  its `answered` event and decision name `rule:NAME`. `answer` only records
  the decision and returns (`coding-loop/FR-461`); each watch tick delivers
  the recorded answers in the unit `lagrange-answer-<run8>` by the hidden
  `deliver RUN` (`coding-loop/FR-462`), and `log RUN` shows the outcome.
  `metrics` opens with the base's
  dependency chains beside their ceilings, and `--json` puts them under
  `chains` in the total row (`coding-loop/FR-493`).

  `stop --loop ID` (`coding-loop/FR-395`) stops the unit of the live loop
  whose id starts with `ID`, keeps the run's worktree and commits, and
  finishes the loop `stopped`; the loop host's claim stays unless
  `--release`, and `--hold CHANGE` keeps the watch off CHANGE until
  `resume --change CHANGE` (`coding-loop/FR-396`).

  `resume --change NAME` also hands NAME back to the watch
  (`coding-loop/FR-609`) when no loop of it is live and its newest code
  loop ended `failed` or `stalled`: a `handed_back` event with the `--by`
  goes on that loop, and the watch starts NAME again from that loop's
  branch in its own unit, within its usual limits, locks, holds and
  claims. It prints the loop it handed back, or why there was none (a
  live loop, a newest loop that ended otherwise, or no loop). The
  hand-back counts for one start: a loop that ends `failed` or `stalled`
  after it needs another `resume --change`, and its wait line says so.

  `ledger` writes and reads the orchestrator ledger (`coding-loop/FR-196`):
  KIND is `lane`, `merge`, `decision` or `plan`, TEXT is at most 280
  characters, and a `decision` is never edited. `brief --orchestrator`
  prints the loops, lanes, merge queue, waiting items, notices, holds, open
  plan and latest decisions, capped at `loop: [orchestrator:
  [brief_bytes:]]`, then a `state-hash:` line over that body and the
  presence line; `--json` prints the three as one object, and
  `--read-only` writes nothing, not even the client file the hand-off
  hook reads.

  `handoff --check` answers `due: compaction`, `due: context`, `due:
  landings` or `due: none` with its figures (`coding-loop/FR-198`), from
  the facts the session reports: `--compacted`, `--context-tokens N` and
  `--since TIME`, the session's start (default: its first `brief`, from
  the client file), after which the `landed` events are counted; `loop: [orchestrator: [handoff:]]` holds the triggers.
  `handoff --reason R --next TEXT` writes the `plan` entry
  `next:<person>`, then prints the brief's `state-hash:` and a `resume:`
  line, the command that starts a fresh session from the brief. It takes
  no lock and is refused to a coder or the runner.

  `window open` opens the person's next window at the reported
  `--context-tokens N`, `window --check` answers `due: window` or `due:
  none` (`coding-loop/FR-753`), and `window close [--note TEXT]` prints
  the window's figures and objectives, records them and opens the next
  window (`coding-loop/FR-754`, `coding-loop/FR-757`); open and close are
  refused to a coder or the runner.

  `state classes` prints the store register of `Gatehouse.Store`, the
  loop's rows from `priv/state_classes.tsv` (`coding-loop/FR-228`,
  `coding-loop/FR-705`); `state check` exits non-zero naming a store id
  contributed twice, each writer
  of the ledger or the orchestrator skill with no row, each `run` kind
  outside the loop store, and each view written by other than its renderer.
  `state memory --dir PATH` lists each memory file of PATH from its name
  and front matter alone: a `user` or `feedback` file stays, and a
  `project` file or one naming a change, lane or branch is listed with
  its home and the command that moves it (`coding-loop/FR-231`). It moves
  nothing.

  `view decisions` and `view queue` render the ledger's decisions and merge
  entries to their default files in the orchestrator's directory
  (or `--out PATH`) behind a header holding the body's hash
  (`coding-loop/FR-230`); `view --check` prints `drifted` with the first
  differing line for a file edited by hand and changes nothing. No command
  reads a view back.

  `import decisions PATH` appends one decision per row of a decision log
  file (date, session, repo, what, why, evidence, undo) that is not yet in
  the ledger, keyed by the row's hash, and prints the rows imported,
  skipped, cut and dropped (`coding-loop/FR-232`). It leaves PATH as it is.

  Every command that acts (`answer`, `approve`, `decide`, `escalate`,
  `priority`, `pause`, `resume`, `claim`, `release`, `plan`, `limits
  --turns` and `run` without `--loop` or `--dry-run`) and every ledger
  write records the person (`LAGRANGE_PERSON`, else the Unix account), the
  surface (`cli`) and `LAGRANGE_SESSION_ID` (`coding-loop/FR-197`); `log
  --person NAME` lists them. A ledger write is refused under
  `GATEHOUSE_ACTOR` `agent` or `runner`.

  `priority`, `limits --turns` and `ledger put` on a known key steer with
  a version (`coding-loop/FR-207`): `--rev R` is the `rev` the command
  read in `brief` or `status`, and the command applies only at that `rev`;
  else it is refused as `stale` with the subject's `rev`, value, person and
  time and a `steer_stale` event. Its repeat by the same person, one `rev`
  behind, reports `already applied`. With `--by orchestrator` the `rev` is
  required; a person at the terminal may omit it.

  `answer`, `decide`, `escalate` and `approve` of a planned draft decide
  their item once (`coding-loop/FR-206`): the first valid act wins, its
  repeat by the same person reports `already applied`, and any other later
  act is refused with `already decided by NAME at TIME` and an
  `item_conflict` event. `--by orchestrator` may not decide an item
  addressed to the person.

  `setup` creates and migrates the database, then writes the OS service
  unit of the profile's `service` (`coding-loop/FR-141`): a `launchd`
  user agent, a `systemd` user unit, or nothing for `none`. The unit
  runs `mix lagrange.loop watch` in this checkout. `setup` prints the
  unit's path and the command that enables it, and never enables it. When
  `.gatehouse.exs` sets no `loop: [prepare:]`, it prints the one the
  product's assets call for (`coding-loop/FR-654`) and writes no file.

  `mcp` serves every other command but `setup` as one MCP tool on standard
  input and output (`coding-loop/FR-009`, `Lagrange.Loop.Mcp`); its acts
  are recorded on the `mcp` surface with their actor, `person` or, under
  `--by orchestrator`, `orchestrator`. While a server runs, `status` names
  an orchestrator present.
  """
  use Mix.Task

  require Ash.Query

  alias Lagrange.Loop.{Git, HostProfile, Log, Runner, ServiceUnit, Status, Watch}

  @repo_child :lagrange_loop_repo_child
  @context :lagrange_loop_context
  @pool_sizes %{run: 2, watch: 4, command: 2}

  @switches [
    force: :boolean,
    base: :string,
    from: :string,
    loop: :string,
    model: :string,
    agent_cli: :string,
    dry_run: :boolean,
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
    policy: :string,
    log: :string,
    stream: :string,
    change: :string,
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
    wait: :integer,
    to: :string
  ]

  # The switches each subcommand takes (`coding-loop/FR-437`); anything else
  # is refused before the command reads or writes.
  @takes %{
    "setup" => [],
    "mcp" => [],
    "run" => [:base, :from, :model, :loop, :agent_cli, :dry_run],
    "status" => [:json],
    "log" => [:staging, :person],
    "answer" => [:by, :agent_cli],
    "deliver" => [:agent_cli],
    "watch" => [:base, :agent_cli, :once, :interval],
    "plan" => [:base, :model, :agent_cli, :note],
    "roadmap" => [:json],
    "approve" => [:by],
    "decide" => [:by, :agent_cli],
    "escalate" => [:by, :reason],
    "priority" => [:by, :rev],
    "inbox" => [:for, :wait],
    "metrics" => [:days, :weeks, :json, :by_change, :policy],
    "prepared" => [:days, :json],
    "deploy" => [:staging, :base, :by],
    "pause" => [:by, :reason, :change, :lifts, :staging, :unprioritized, :steward],
    "resume" => [:by, :change, :staging, :unprioritized, :stream, :steward],
    "stop" => [:loop, :by, :reason, :release, :hold],
    "limits" => [:by, :turns, :rev],
    "gc" => [:base, :dry_run, :rehearsals],
    "react" => [],
    "steward" => [:check, :dry_run, :policy, :log],
    "claim" => [],
    "release" => [:force],
    "record_turn" => [],
    "rehearse" => [:agent_cli, :model, :on, :stale],
    "ledger" => [:by, :rev, :state, :data, :kind, :person, :days, :json],
    "brief" => [:orchestrator, :base, :json, :read_only, :opening],
    "handoff" => [:base, :check, :compacted, :context_tokens, :since, :reason, :next],
    "window" => [:base, :check, :compacted, :context_tokens, :note],
    "reap" => [:loop],
    "state" => [:dir],
    "view" => [:out, :dir, :check, :repo, :actor],
    "import" => [],
    "hosts" => [:json, :dir, :default],
    "raise" => [:base, :to]
  }

  @impl Mix.Task
  def run(args), do: command(args, [])

  # `coding-loop/FR-509`: configures the apps without compiling the
  # project's own sources, and without its consolidated protocols, which
  # may predate the dependencies Mix compiled to find this task.
  defp configure do
    case Mix.Task.run("app.config", ["--no-compile", "--no-validate-compile-env"]) do
      :noop -> :ok
      _ -> unconsolidate(Mix.Project.consolidation_path())
    end
  end

  defp unconsolidate(consolidated) do
    Code.delete_path(consolidated)

    # The loaded modules whose beam is in `consolidated`: no atom is made.
    dir = consolidated |> Path.expand() |> Kernel.<>("/") |> String.to_charlist()

    for {module, path} when is_list(path) <- :code.all_loaded(), List.starts_with?(path, dir) do
      :code.purge(module)
      :code.delete(module)
    end
  end

  @doc false
  # `args` as `run/1` takes them, from the `:surface` given (default
  # `cli`), with `:runner` merged into the options of a run `answer` resumes.
  @spec command([String.t()], keyword()) :: term()
  def command(args, context) do
    Process.put(@context, context)
    {opts, rest, invalid} = OptionParser.parse(args, strict: @switches)
    switches!(List.first(rest), opts, invalid)
    lifts!(opts)
    Lagrange.Loop.BuildLock.report(Mix.Project.build_path(), &configure/0)
    staging = opts[:staging] == true
    unprioritized = opts[:unprioritized] == true
    steward = opts[:steward] == true
    check = opts[:check] == true
    stream = opts[:stream]
    stale = opts[:stale] == true
    change = opts[:change]
    orchestrator = opts[:orchestrator] == true
    profile = HostProfile.load!(cwd())
    Process.put(@repo_child, repo_child(rest, opts))
    if command = intervention(rest, opts), do: with_repo(fn -> intervene(command, by(opts)) end)
    if act = act(rest, opts), do: with_repo(fn -> record_act(act, opts) end)
    person = opts[:person]

    case rest do
      ["setup"] ->
        setup(profile)

      ["mcp"] ->
        with_repo(&mcp/0)

      ["run" | [_ | _] = changes] ->
        cond do
          opts[:dry_run] -> dry_run(changes, opts)
          opts[:loop] -> as_runner(fn -> started(opts, profile) end)
          true -> loop(changes, opts, profile)
        end

      ["status"] ->
        with_repo(fn -> status(profile, opts) end)

      ["log"] when staging ->
        with_repo(fn -> Mix.shell().info(Lagrange.Loop.Staging.log(cwd())) end)

      ["log"] when is_binary(person) ->
        with_repo(fn -> acts(person) end)

      ["log" | prefix] ->
        with_repo(fn -> log(List.first(prefix)) end)

      ["answer", run, text] ->
        with_repo(fn -> answer(run, text, opts) end)

      ["deliver", run] ->
        with_repo(fn -> as_runner(fn -> deliver(run, opts, profile) end) end)

      ["watch"] ->
        with_repo(fn -> as_runner(fn -> watch(opts, profile) end) end)

      ["plan", change] ->
        with_repo(fn -> as_runner(fn -> plan(change, opts, profile) end) end)

      ["roadmap"] ->
        Mix.Task.rerun("gatehouse.openspec.roadmap", if(opts[:json], do: ["--json"], else: []))

      ["approve" | [_ | _] = names] ->
        with_repo(fn -> approve(names, opts) end)

      ["decide", id, answer] ->
        with_repo(fn -> decide(id, answer, opts) end)

      ["escalate", id] ->
        with_repo(fn -> escalate(id, opts) end)

      ["priority", change, value] ->
        with_repo(fn -> priority(change, value, opts) end)

      ["inbox"] ->
        with_repo(fn -> inbox(opts) end)

      ["metrics"] ->
        with_repo(fn -> if opts[:by_change], do: change_metrics(opts), else: metrics(opts) end)

      ["prepared"] ->
        with_repo(fn -> prepared(opts) end)

      ["deploy"] when staging ->
        with_repo(fn -> as_runner(fn -> deploy_staging(opts) end) end)

      ["pause"] when steward ->
        with_repo(fn -> pause_steward(opts) end)

      ["resume"] when steward ->
        with_repo(fn -> resume_steward(opts) end)

      ["pause"] when staging ->
        with_repo(fn -> pause_staging(opts) end)

      ["resume"] when staging ->
        with_repo(fn -> resume_staging(opts) end)

      ["resume"] when stream != nil ->
        with_repo(fn -> resume_stream(opts) end)

      ["resume"] when change != nil ->
        with_repo(fn -> resume_change(opts) end)

      ["pause"] when change != nil ->
        with_repo(fn -> pause_change(opts) end)

      ["pause"] when unprioritized ->
        with_repo(fn -> pause_unprioritized(opts) end)

      ["resume"] when unprioritized ->
        with_repo(fn -> resume_unprioritized(opts) end)

      ["pause"] ->
        with_repo(fn -> pause(opts) end)

      ["resume"] ->
        with_repo(fn -> resume(opts) end)

      ["stop"] ->
        with_repo(fn -> stop(opts) end)

      ["limits"] ->
        with_repo(fn -> limits(opts, profile) end)

      ["gc"] ->
        with_repo(fn ->
          if opts[:rehearsals], do: gc_rehearsals(opts), else: gc(opts, profile)
        end)

      ["react"] ->
        with_repo(fn -> react() end)

      ["steward"] when check ->
        steward_check()

      ["steward"] ->
        with_repo(fn -> steward(opts) end)

      ["claim", change] ->
        claim(change)

      ["release", change] ->
        release(change, opts[:force] == true)

      ["record_turn", transcript, name] ->
        record_turn(transcript, name)

      ["rehearse" | names] when names != [] or stale ->
        with_repo(fn -> rehearse(names, opts, profile) end)

      ["ledger", "put", kind, key, text] ->
        with_repo(fn -> ledger_put(kind, key, text, opts) end)

      ["ledger", "done", kind, key] ->
        with_repo(fn -> ledger_done(kind, key) end)

      ["ledger", "list"] ->
        with_repo(fn -> ledger_list(opts) end)

      ["ledger", "repeats"] ->
        with_repo(fn -> ledger_repeats(opts) end)

      ["brief"] when orchestrator ->
        with_repo(fn -> brief(opts, profile) end)

      ["handoff"] ->
        with_repo(fn -> handoff(opts) end)

      ["window" | rest] ->
        with_repo(fn -> window(rest, opts) end)

      ["reap"] ->
        reap(opts, profile)

      ["state", "classes"] ->
        Mix.shell().info(Gatehouse.Store.render(stores!()))

      ["state", "check"] ->
        state_check()

      ["state", "memory"] ->
        with_repo(fn -> state_memory(opts) end)

      ["view"] when check ->
        with_repo(fn -> view_check(opts) end)

      ["view", name] ->
        with_repo(fn -> view(name, opts) end)

      ["import", "decisions", path] ->
        with_repo(fn -> import_decisions(path) end)

      ["hosts" | args] ->
        hosts(args, opts, profile)

      ["raise", dep] ->
        with_repo(fn -> pin_raise(dep, opts) end)

      _ ->
        Mix.raise(
          "usage: mix lagrange.loop setup | mcp | run CHANGE... | status | log [LOOP | --staging] | deploy --staging | answer RUN TEXT | decide ITEM ANSWER | escalate ITEM | watch | plan CHANGE | roadmap | approve CHANGE... | priority CHANGE N|none [--rev R] | inbox [--for person|orchestrator] [--wait SECONDS] | metrics [--days N | --weeks N] [--by-change] [--json] | prepared [--days N] [--json] | pause [--staging | --unprioritized | --steward | --change NAME [--lifts COND]] [--by orchestrator] [--reason TEXT] | stop --loop ID [--by orchestrator] [--reason TEXT] [--release] [--hold CHANGE] | resume [--staging | --unprioritized | --steward | --stream NAME | --change NAME] | limits [--turns N|none --rev R] | gc [--rehearsals] [--dry-run] | react | steward | claim CHANGE | release [--force] CHANGE | record_turn TRANSCRIPT NAME | rehearse CHANGE... [--on HOST] | rehearse --stale | ledger put KIND KEY TEXT [--rev R] | ledger done KIND KEY | ledger list | ledger repeats [--days N] [--json] | brief --orchestrator [--opening] | reap --loop RUN | handoff --check [--compacted] [--context-tokens N] [--since TIME] | handoff --reason R --next TEXT | window open|close [--note TEXT] [--context-tokens N] | window --check [--compacted] [--context-tokens N] | state classes | state check | state memory --dir PATH | view decisions|queue [--out PATH] [--repo NAME] [--actor ACTOR] | view --check [--dir DIR] | import decisions PATH | hosts [--json] | hosts add NAME SSH_TARGET --dir PATH [--default] | hosts check [NAME] [--json] | hosts remove NAME | raise DEP [--to SHA]"
        )
    end
  end

  # `coding-loop/FR-437`, `coding-loop/FR-438`: an unknown, foreign or
  # mistyped switch, or a `--by` other than `person` or `orchestrator`, ends
  # the command before anything runs. An unknown subcommand gets the usage.
  defp switches!(command, opts, invalid) do
    with takes when is_list(takes) <- Map.get(@takes, command) do
      refused =
        Enum.map(invalid, fn
          {switch, nil} -> switch
          {switch, value} -> "#{switch} #{value}"
        end) ++ for({key, _} <- opts, key not in takes, do: switch(key))

      if refused != [] do
        Mix.raise(
          "mix lagrange.loop #{command}: refused #{Enum.join(Enum.uniq(refused), ", ")}, " <>
            "a switch #{command} does not take or a value of the wrong type; nothing ran; " <>
            takes(command, takes)
        )
      end

      if (by = opts[:by]) && not actor?(command, by) do
        Mix.raise(
          "mix lagrange.loop #{command}: --by #{by} names no actor; --by takes person or orchestrator" <>
            if(command == "answer", do: " or rule:NAME", else: "")
        )
      end
    end
  end

  # `answer` also takes `--by rule:NAME` (`coding-loop/FR-381`): the watch's
  # answer to an orphan ask.
  defp actor?(_command, by) when by in ["person", "orchestrator"], do: true
  defp actor?("answer", "rule:" <> name), do: name =~ ~r/^[a-z][a-z0-9_-]*$/
  defp actor?(_command, _by), do: false

  defp takes(command, []), do: "#{command} takes no switch"

  defp takes(command, takes),
    do: "#{command} takes #{Enum.map_join(takes, ", ", &(switch(&1) <> value(@switches[&1])))}"

  defp switch(key), do: "--" <> String.replace(Atom.to_string(key), "_", "-")

  defp value(:boolean), do: ""
  defp value(:integer), do: " N"
  defp value(:string), do: " TEXT"

  @doc false
  @spec repo_child([String.t()], keyword()) :: {module(), keyword()}
  def repo_child(rest, opts) do
    repo = Path.basename(cwd())

    {role, name} =
      case rest do
        ["run", change | _] ->
          {:run, Enum.join(["run" | List.wrap(opts[:loop])] ++ [change], ":")}

        ["watch" | _] ->
          {:watch, "watch:" <> repo}

        [command | _] ->
          {:command, "#{command}:#{repo}"}

        [] ->
          {:command, repo}
      end

    {Lagrange.Loop.Repo,
     pool_size: Map.fetch!(@pool_sizes, role),
     parameters: [application_name: "lagrange-loop:" <> name]}
  end

  defp pin_raise(dep, opts) do
    case Lagrange.Loop.PinRaise.run(File.cwd!(), dep, Keyword.take(opts, [:base, :to])) do
      {:refused, message} ->
        Mix.raise(message)

      {outcome, result} ->
        for step <- result.steps do
          if step[:output], do: Mix.shell().info(step.output)
          Mix.shell().info("#{step.step}: #{step.result}")
        end

        Mix.shell().info("#{dep} #{outcome} at #{result.target}")
        if outcome == :failed, do: exit({:shutdown, 1})
    end
  end

  defp reap(opts, profile) do
    run = opts[:loop] || Mix.raise("reap needs --loop RUN")

    for {user, {:error, why}} <- Lagrange.Loop.PoolReap.run(profile, run),
        do: Mix.shell().error("reap #{run}: #{user} refused: #{inspect(why)}")

    :ok
  end

  # A rule's answer is no one's intervention.
  defp intervention(["answer", _, _], opts),
    do: if(!String.starts_with?(to_string(opts[:by]), "rule:"), do: "answer")

  defp intervention(["release", _], opts), do: if(opts[:force], do: "release --force")
  defp intervention(["pause"], _opts), do: "pause"
  defp intervention(["resume"], _opts), do: "resume"

  defp intervention(["run" | [_ | _]], opts),
    do: if(!opts[:loop] and !opts[:dry_run], do: "run")

  defp intervention(_rest, _opts), do: nil

  # The commands that act (`coding-loop/FR-197`). Reads record nothing, and
  # the ledger records its own writes.
  @acts ~w(answer approve decide escalate priority pause resume claim release plan deploy)

  defp act(["run" | [_ | _] = changes], opts),
    do: if(!opts[:loop] and !opts[:dry_run], do: {"run", Enum.join(changes, " ")})

  defp act(["limits"], opts), do: if(t = opts[:turns], do: {"limits", "--turns #{t}"})

  # The reason the orchestrator gives an escalation stays with its act.
  defp act(["escalate", id], opts),
    do:
      {"escalate", Enum.join([id | List.wrap(opts[:reason] && "--reason #{opts[:reason]}")], " ")}

  defp act([command | args], _opts) when command in @acts, do: {command, Enum.join(args, " ")}
  defp act(_rest, _opts), do: nil

  defp record_act({command, subject}, opts),
    do:
      Lagrange.Loop.Orchestrator.act(cwd(), command, subject,
        surface: surface(),
        actor: by(opts)
      )

  defp surface, do: Keyword.get(Process.get(@context, []), :surface) || "cli"

  defp cwd, do: Keyword.get(Process.get(@context, []), :root) || File.cwd!()

  # `coding-loop/FR-009`: standard output carries the protocol, so the
  # log goes to standard error.
  defp mcp do
    _ = :logger.remove_handler(:default)

    :ok =
      :logger.add_handler(:default, :logger_std_h, %{
        config: %{type: :standard_error},
        formatter: Logger.default_formatter()
      })

    Lagrange.Loop.Mcp.serve(root: cwd())
  end

  defp acts(person) do
    case Lagrange.Loop.Orchestrator.acts(cwd(), person) do
      [] -> Mix.shell().info("no act of #{person}")
      lines -> Enum.each(lines, &Mix.shell().info(&1))
    end
  end

  defp lifts!(opts) do
    cond do
      is_nil(opts[:lifts]) ->
        :ok

      is_nil(opts[:change]) ->
        Mix.raise("pause: --lifts COND takes --change NAME")

      true ->
        with {:error, r} <- Lagrange.Loop.HoldLift.parse(opts[:lifts]),
             do: Mix.raise("pause --change #{opts[:change]}: " <> r)
    end
  end

  defp intervene(command, by) do
    Ash.create!(
      Lagrange.Loop.Store.Event,
      %{
        repo_root: cwd(),
        kind: "intervention",
        data: %{"command" => command, "by" => by}
      },
      action: :record
    )
  end

  # `coding-loop/FR-369/S3`: the wakes per ISO week, with one item for a
  # week that did not fall.
  defp metrics(opts),
    do: if(is_integer(opts[:weeks]), do: metrics_weeks(opts), else: metrics_days(opts))

  defp metrics_weeks(opts) do
    weeks =
      Lagrange.Loop.Steward.Wakes.weeks(cwd(), opts[:weeks], DateTime.utc_now(),
        policy: opts[:policy]
      )

    if opts[:json] do
      Mix.shell().info(JSON.encode!(weeks))
    else
      for w <- weeks do
        Mix.shell().info(
          "#{w["week"]}  wakes per day #{w["wakes_per_day"]} (#{percent(w["wakes_change"])})  " <>
            "tokens per wake #{figure(w["tokens_per_wake"])} (#{percent(w["tokens_change"])})"
        )
      end
    end
  end

  # One row per change (`coding-loop/FR-484`), `!` after a column that misses.
  defp change_metrics(opts) do
    rows = Status.by_change(cwd(), opts[:days] || 7, DateTime.utc_now())

    if opts[:json] do
      Mix.shell().info(JSON.encode!(rows))
    else
      for r <- rows do
        mark = &if(&1 in r["misses"], do: "!", else: "")
        wait = if r["wait"], do: "#{r["wait"]}%", else: "n/a"

        Mix.shell().info(
          "#{r["change"]}  turns #{r["turns"]}  tools/msg #{r["tools_per_message"] || "n/a"}#{mark.("tools/msg")}  " <>
            "wait #{wait}#{mark.("wait")}  refused waits #{r["refused_waits"] || "n/a"}  " <>
            "polls #{r["polls"] || "n/a"}#{mark.("polls")}"
        )
      end
    end
  end

  defp metrics_days(opts) do
    rows =
      Status.metrics(cwd(), opts[:days] || 7, DateTime.utc_now(), policy: opts[:policy])

    chains = Status.chains(cwd())

    if opts[:json] do
      # The rows stay a list of maps (`coding-loop/FR-275`); the chain
      # figures are a snapshot, not a sum, and ride on the total row.
      {days, [total]} = Enum.split(rows, -1)
      Mix.shell().info(JSON.encode!(days ++ [Map.put(total, "chains", chains)]))
    else
      for line <- Status.chain_lines(chains), do: Mix.shell().info(line)

      for r <- rows do
        Mix.shell().info(
          "#{r["day"]}  idle #{r["idle_hours"]}h  red #{r["red_hours"]}h  failed units #{r["failed_units"]}  parked #{r["parked"]}  interventions #{r["interventions"]}  oom kills #{r["oom_killed"]}  refused #{r["refused"]}  crashed #{r["crashed"]}" <>
            "  asks #{r["asks"]} (open age median #{figure(r["ask_age_median_hours"])}h, largest #{figure(r["ask_age_max_hours"])}h)  red idle #{r["red_idle_minutes"]}m  untouched #{figure(r["untouched_share"])}  wakes #{r["wakes"]} (tokens per wake median #{figure(r["tokens_per_wake_median"])}, largest #{figure(r["tokens_per_wake_max"])})  " <>
            adherence_line(r) <> if(r["unattended"], do: "  unattended", else: "")
        )
      end
    end
  end

  defp figure(nil), do: "-"
  defp figure(value), do: value

  defp percent(nil), do: "-"
  defp percent(change) when change > 0, do: "+#{change} percent"
  defp percent(change), do: "#{change} percent"

  # The turn figures of `coding-loop/FR-482`, `!` after one that misses its target.
  defp adherence_line(r) do
    mark = &if(&1 in r["misses"], do: "!", else: "")
    wait = if r["wait"], do: "#{r["wait"]}%", else: "n/a"

    "wait #{wait}#{mark.("wait")}  tools/msg #{r["tools_per_message"] || "n/a"}#{mark.("tools/msg")}  " <>
      "cache/task #{r["cache_per_task"] || "n/a"}"
  end

  defp prepared(opts) do
    days = opts[:days] || 7
    since = DateTime.add(DateTime.utc_now(), -days * 86_400, :second)
    report = Lagrange.Loop.Prepared.report(Lagrange.Loop.Prepared.events(cwd(), since))

    if opts[:json],
      do: Mix.shell().info(JSON.encode!(report)),
      else: Enum.each(Lagrange.Loop.Prepared.lines(report, days), fn l -> Mix.shell().info(l) end)
  end

  defp rehearse(names, opts, profile) do
    root = cwd()

    rehearsal =
      [model: opts[:model], profile: profile, progress: &say/1] ++
        if(cli = opts[:agent_cli], do: [executable: cli], else: [])

    stale =
      if opts[:stale],
        do: Lagrange.Loop.Rehearsal.pending(root, Lagrange.Loop.Config.rehearsal_pending()),
        else: []

    on = opts[:on]

    case Enum.uniq(names ++ stale) do
      [] ->
        Mix.shell().info(
          "no change holds a missing or stale rehearsal of this lib tree: nothing to rehearse"
        )

      changes when on != nil ->
        rehearse_on(root, changes, on)

      changes ->
        case Lagrange.Loop.Rehearsal.run(root, changes, rehearsal) do
          {:ok, :converged, [path | _] = paths} ->
            Mix.shell().info(
              File.read!(path) <> "\n" <> Enum.map_join(paths, "\n", &"wrote #{&1}")
            )

          {:error, text} ->
            Mix.raise(text)
        end
    end
  end

  # On the loop host (`coding-loop/FR-473`): the exit status is the rehearsal's.
  defp rehearse_on(root, changes, name) do
    with {:ok, host} <- Lagrange.Loop.RehearseOnHost.resolve(root, name),
         {:ok, head, out} <- Lagrange.Loop.RehearseOnHost.run(root, changes, host) do
      Mix.shell().info(out <> "the lane is at #{head}, the record's commit from #{name}")
    else
      {:error, text} -> Mix.raise(text, exit_status: 2)
      {:error, status, text} -> Mix.raise(text, exit_status: status)
    end
  end

  defp record_turn(transcript, name) do
    lines =
      if(transcript == "-", do: IO.stream(:stdio, :line), else: File.stream!(transcript))
      |> Enum.reject(&(String.trim(&1) == ""))
      |> Enum.map(&JSON.decode!/1)

    case Lagrange.Loop.Agent.Transcript.fixture(lines, System.user_home!()) do
      {:ok, events} ->
        dir =
          if File.dir?("packages/lagrange_loop"),
            do: "packages/lagrange_loop/test/fixtures/loop/turns",
            else: "test/fixtures/loop/turns"

        path = Path.join(dir, "#{name}.jsonl")
        File.mkdir_p!(dir)
        File.write!(path, Enum.map_join(events, &[JSON.encode!(&1), "\n"]))
        Mix.shell().info("wrote #{path}")

      {:error, field} ->
        Mix.raise(
          "record_turn: #{field} holds a credential-shaped string or an IPv4 address; no fixture written"
        )
    end
  end

  defp watch(opts, profile) do
    root = cwd()
    agent_opts = if cli = opts[:agent_cli], do: [executable: cli], else: []
    tick_opts = Keyword.take(opts, [:base]) ++ [agent_opts: agent_opts, profile: profile]

    if opts[:once] do
      decision =
        Watch.tick(
          root,
          tick_opts ++ [start: fn kind, changes, o -> Watch.run(root, kind, changes, o) end]
        )

      Mix.shell().info(Watch.summary(decision))
    else
      interval = opts[:interval] || Lagrange.Loop.Config.load(root)[:interval]

      {:ok, _} = Lagrange.Loop.StateReporter.start_link(root: root)
      Watch.Stop.on_sigterm(self())
      watch_ticks(root, tick_opts, interval * 1000)
    end
  end

  defp watch_ticks(root, tick_opts, wait) do
    Mix.shell().info(Watch.summary(Watch.tick(root, tick_opts)))

    receive do
      :stop -> Mix.shell().info("stopped; the running loops go on in their units")
    after
      wait -> watch_ticks(root, tick_opts, wait)
    end
  end

  defp plan(change, opts, profile) do
    agent_opts = if cli = opts[:agent_cli], do: [executable: cli], else: []
    notes = List.wrap(opts[:note])

    case Lagrange.Loop.PlanRun.run(
           cwd(),
           change,
           Keyword.take(opts, [:base, :model]) ++
             [agent_opts: agent_opts, notes: notes, profile: profile]
         ) do
      {:refused, reasons} ->
        Mix.raise("the plan run refused to start:\n" <> Enum.map_join(reasons, "\n", &"- #{&1}"))

      {:ok, outcome, loop} ->
        Mix.shell().info("plan run #{String.slice(loop.id, 0, 8)} of #{change}: #{outcome}")
        code = Runner.exit_code(outcome)
        if code != 0, do: exit({:shutdown, code})
    end
  end

  defp priority(change, value, opts) do
    root = cwd()

    with {:ok, value} <- Lagrange.Loop.Priority.parse(value),
         {:ok, how, subject} <- Lagrange.Loop.Steer.priority(root, change, value, steer(opts)) do
      case how do
        :applied ->
          sha = String.slice(Git.run!(root, ["rev-parse", "HEAD"]), 0, 12)

          Mix.shell().info(
            "#{change}: priority #{value} in #{sha}, priority at rev #{subject.rev}"
          )

        :already_applied ->
          Mix.shell().info(
            "#{change}: priority #{value} already applied, priority at rev #{subject.rev}"
          )
      end
    else
      :error -> Mix.raise("priority takes a non-negative integer or none")
      {:error, reason} -> Mix.raise(reason)
    end
  end

  defp steer(opts), do: Keyword.take(opts, [:rev, :by]) ++ [surface: surface()]

  # `--for` keeps one addressee's items; `--wait SECONDS` first blocks until
  # a new item opens for it, keeping the wait marker (`coding-loop/FR-756`).
  defp inbox(opts) do
    root = cwd()
    addressee = opts[:for]

    if seconds = opts[:wait],
      do:
        Lagrange.Loop.Inbox.wait(
          root,
          addressee,
          seconds,
          Lagrange.Env.get("LAGRANGE_SESSION_ID")
        )

    view = Watch.view(root, Git.run!(root, ["rev-parse", "HEAD"]), [])
    rows = Watch.read(view, Gatehouse.OpenSpec.settings(view))

    for run <- Lagrange.Loop.Inbox.withdraw(root, view) do
      log = "mix lagrange.loop log #{String.slice(run.loop_id, 0, 8)}"
      Mix.shell().info("none\twithdrawn\t#{run.change} #{run.task}\t#{run.ask}\t#{log}")
    end

    case Enum.filter(Lagrange.Loop.Inbox.entries(root, rows), &(addressee in [nil, &1.addressee])) do
      [] ->
        Mix.shell().info("nothing waits on a decision")

      entries ->
        for e <- entries do
          at = Enum.join(Enum.reject([e.change, e.task], &is_nil/1), " ")
          Mix.shell().info("#{e.addressee}\t#{e.kind}\t#{at}\t#{e.reason}\t#{e.evidence}")
        end
    end
  end

  defp pause(opts) do
    Ash.create!(
      Lagrange.Loop.Store.Hold,
      %{repo_root: cwd(), target: "all", reason: opts[:reason] || "paused", by: by(opts)},
      action: :place
    )

    Mix.shell().info("every start is held until mix lagrange.loop resume")
  end

  defp resume(opts) do
    holds =
      Lagrange.Loop.Store.Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(target == "all" and repo_root == ^cwd())
      |> Ash.read!()

    Enum.each(holds, &Ash.update!(&1, %{lifted_by: by(opts)}, action: :lift))
    Mix.shell().info("lifted #{length(holds)} hold(s)")
  end

  # `coding-loop/FR-046`: the hold `staging` stops staging deploys and nothing else.
  defp pause_staging(opts) do
    Lagrange.Loop.Staging.pause(cwd(), by(opts), opts[:reason] || "paused")
    Mix.shell().info("staging deploys are held until mix lagrange.loop resume --staging")
  end

  # `coding-loop/FR-045`: the deploy out of turn skips only the quiet window.
  defp deploy_staging(opts) do
    base = if b = opts[:base], do: [base: b], else: []

    case Lagrange.Loop.Staging.call(cwd(), by(opts), base) do
      :off ->
        Mix.raise("no staging host: set loop: [staging: [host:]]")

      {:waiting, reason} ->
        Mix.raise("staging deploy refused: " <> reason)

      {:failed, %{commit: c, step: step}} ->
        Mix.raise(
          "staging deploy of #{String.slice(c, 0, 12)} failed at #{step}; staging is held, see mix lagrange.loop log --staging"
        )

      {:deployed, %{commit: c}} ->
        Mix.shell().info("staging runs #{String.slice(c, 0, 12)}")
    end
  end

  defp resume_staging(opts) do
    {:ok, n} = Lagrange.Loop.Staging.resume(cwd(), by(opts))
    Mix.shell().info("lifted #{n} staging hold(s)")
  end

  # `coding-loop/FR-367`: the hold `steward` stops the steward before its next action.
  defp pause_steward(opts) do
    Lagrange.Loop.Steward.Pause.pause(cwd(), by(opts), opts[:reason] || "paused")
    Mix.shell().info("the steward is held until mix lagrange.loop resume --steward")
  end

  defp resume_steward(opts) do
    {:ok, n} = Lagrange.Loop.Steward.Pause.resume(cwd(), by(opts))
    Mix.shell().info("lifted #{n} steward hold(s)")
  end

  # `coding-loop/FR-517`, design D4: 0 free to start, 1 held (systemd skips the unit),
  # 255 when the holds cannot be read (systemd fails the unit).
  defp steward_check do
    code =
      try do
        with_repo(fn ->
          case Lagrange.Loop.Steward.Pause.held(cwd()) do
            nil ->
              0

            text ->
              Mix.shell().info(text)
              1
          end
        end)
      rescue
        error -> unreadable(Exception.message(error))
      catch
        :exit, reason -> unreadable(inspect(reason))
      end

    if code != 0, do: exit({:shutdown, code})
  end

  defp unreadable(why) do
    Mix.shell().error("the steward's holds cannot be read: " <> why)
    255
  end

  defp steward(opts) do
    shadow = opts[:dry_run] == true
    pass_opts = [root: cwd(), policy: opts[:policy], log: opts[:log], shadow: shadow]
    results = Lagrange.Loop.Steward.pass(pass_opts)

    if shadow, do: shadow_lines(results), else: steward_lines(results)

    case Lagrange.Loop.Steward.Digest.entries(cwd(), DateTime.utc_now()) do
      [] -> :ok
      held -> Mix.shell().info("today's steward digest lists #{length(held)} escalation(s)")
    end
  end

  defp steward_lines(results) do
    for {key, result} <- results do
      Mix.shell().info("#{key}: #{if is_binary(result), do: result, else: inspect(result)}")
    end
  end

  # coding-loop/FR-497, design D6: each record, the counts, and whether the log took them.
  defp shadow_lines(results) do
    records = for {_key, {:shadow, record}} <- results, do: record
    Enum.each(records, &Mix.shell().info(Lagrange.Loop.Steward.Shadow.line(&1)))
    Mix.shell().info(Lagrange.Loop.Steward.Shadow.summary(records))

    case for(%{log: {:error, reason}} <- records, do: reason) do
      [] -> :ok
      [reason | _] -> Mix.shell().error("the decision log took no shadow row: #{reason}")
    end
  end

  defp pause_unprioritized(opts) do
    Lagrange.Loop.PriorityHold.pause(cwd(), by(opts), opts[:reason] || "paused")

    Mix.shell().info(
      "only changes with a priority start until mix lagrange.loop resume --unprioritized"
    )
  end

  defp resume_stream(opts) do
    {:ok, n} = Lagrange.Loop.StreamCost.resume(cwd(), opts[:stream], by(opts))
    Mix.shell().info("lifted #{n} hold(s) of stream #{opts[:stream]}")
  end

  defp resume_change(opts) do
    {:ok, n} = Lagrange.Loop.Spend.resume(cwd(), opts[:change], by(opts))
    Mix.shell().info("lifted #{n} hold(s) of change #{opts[:change]}")
    {_, line} = Lagrange.Loop.Handback.hand_back(cwd(), opts[:change], by(opts))
    Mix.shell().info(line)
  end

  defp resume_unprioritized(opts) do
    {:ok, n} = Lagrange.Loop.PriorityHold.resume(cwd(), by(opts))
    Mix.shell().info("lifted #{n} unprioritized hold(s)")
  end

  # `coding-loop/FR-436`: one change held, the loops that run it stopped,
  # every other change left running.
  defp pause_change(opts) do
    change = opts[:change]

    case Lagrange.Loop.Stop.pause_change(
           cwd(),
           change,
           [by: by(opts)] ++ Keyword.take(opts, [:reason, :lifts])
         ) do
      {:ok, stopped} ->
        loops =
          if stopped == [],
            do: "no loop ran it",
            else:
              "stopped loop(s) #{Enum.join(stopped, ", ")}, their work kept and claims released"

        until = if l = opts[:lifts], do: l, else: "mix lagrange.loop resume --change #{change}"
        Mix.shell().info("#{change}: held until #{until}; #{loops}")

      {:error, reason} ->
        Mix.raise("pause --change #{change}: the hold stands, but #{reason}")
    end
  end

  # `coding-loop/FR-395`, `coding-loop/FR-396`: one loop's run, not the watch.
  defp stop(opts) do
    id = opts[:loop] || Mix.raise("stop: --loop ID is required")

    case Lagrange.Loop.Stop.run(
           cwd(),
           id,
           [by: by(opts)] ++ Keyword.take(opts, [:reason, :release, :hold])
         ) do
      {:ok, loop} ->
        Mix.shell().info(
          "loop #{String.slice(loop.id, 0, 8)} #{Enum.join(loop.changes, ", ")}: stopped; " <>
            stop_tail(loop, opts)
        )

      {:error, reason} ->
        Mix.raise(reason)
    end
  end

  defp stop_tail(loop, opts) do
    claim = if opts[:release], do: "claim released", else: "claim kept"
    hold = if c = opts[:hold], do: "; held until mix lagrange.loop resume --change #{c}", else: ""

    "its worktree and commits are kept, #{claim}#{hold}; see mix lagrange.loop log #{String.slice(loop.id, 0, 8)}"
  end

  defp by(opts) do
    case opts[:by] do
      "orchestrator" -> "orchestrator"
      "rule:" <> _ = rule -> rule
      _ -> "person"
    end
  end

  defp ledger_put(kind, key, text, opts) do
    data =
      case opts[:data] && JSON.decode(opts[:data]) do
        nil -> []
        {:ok, %{} = map} -> [data: map]
        _ -> Mix.raise("ledger put: --data is a JSON object")
      end

    state = if s = opts[:state], do: [state: s], else: []

    case Lagrange.Loop.Orchestrator.put(
           cwd(),
           kind,
           key,
           text,
           data ++ state ++ steer(opts)
         ) do
      {:ok, entry} -> Mix.shell().info(Lagrange.Loop.Orchestrator.line(entry))
      {:error, reason} -> Mix.raise("ledger put: " <> reason)
    end
  end

  defp ledger_done(kind, key) do
    case Lagrange.Loop.Orchestrator.done(cwd(), kind, key, surface: surface()) do
      {:ok, entry} -> Mix.shell().info(Lagrange.Loop.Orchestrator.line(entry))
      {:error, reason} -> Mix.raise("ledger done: " <> reason)
    end
  end

  defp view(name, opts) do
    unless name in Lagrange.Loop.Views.names(),
      do: Mix.raise("view: #{name} is not a view; give decisions or queue")

    path = opts[:out] || Lagrange.Loop.Views.path(name)
    entries = Lagrange.Loop.Orchestrator.list(if(opts[:repo], do: nil, else: cwd()))
    text = Lagrange.Loop.Views.render(name, Lagrange.Loop.Views.select(entries, opts))
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
    Mix.shell().info("view #{name}: #{path}")
  end

  defp import_decisions(path) do
    case Lagrange.Loop.State.Import.decisions(cwd(), path, surface: surface()) do
      {:ok, c} ->
        Mix.shell().info(
          "import decisions: #{c.imported} imported, #{c.skipped} skipped as already present, #{c.cut} cut, #{c.dropped} dropped"
        )

      {:error, reason} ->
        Mix.raise("import decisions: " <> reason)
    end
  end

  defp view_check(opts) do
    entries = Lagrange.Loop.Orchestrator.list(cwd())
    dir = opts[:dir] || Lagrange.Loop.Views.dir()

    for name <- Lagrange.Loop.Views.names(),
        do:
          Mix.shell().info(
            Lagrange.Loop.Views.check(name, Lagrange.Loop.Views.path(name, dir), entries)
          )
  end

  # `coding-loop/FR-404`: the person's loop hosts of this product.
  defp hosts(args, opts, profile) do
    root = cwd()
    context = Keyword.take(Process.get(@context, []), [:host_cmd, :env])

    case args do
      [] ->
        hosts = Lagrange.Loop.Hosts.list(root, context)
        if opts[:json], do: say(JSON.encode!(hosts)), else: Enum.each(hosts, &say(host_line(&1)))

      ["add", name, ssh] ->
        dir =
          opts[:dir] ||
            Mix.raise("hosts add: give --dir PATH, the product's checkout on the host")

        add = context ++ [default: opts[:default] == true]

        case Lagrange.Loop.Hosts.add(root, name, ssh, dir, add) do
          :ok -> say("hosts: #{name} recorded in #{Lagrange.Loop.Hosts.file(env(context))}")
          {:error, reason} -> Mix.raise(reason)
        end

      ["remove", name] ->
        case Lagrange.Loop.Hosts.remove(root, name, context) do
          :ok -> say("hosts: #{name} removed")
          {:error, reason} -> Mix.raise(reason)
        end

      ["check" | name] ->
        hosts = Lagrange.Loop.Hosts.check(root, List.first(name), context)

        if opts[:json],
          do: say(JSON.encode!(hosts)),
          else: Enum.each(hosts, &say(host_line(&1) <> " " <> &1["state"]))

      ["probe"] ->
        block = HostProfile.block(profile, Lagrange.Loop.Config.load(root))
        say(JSON.encode!(Lagrange.Loop.Hosts.probe(root, block)))

      _ ->
        Mix.raise(
          "usage: mix lagrange.loop hosts [--json] | hosts add NAME SSH_TARGET --dir PATH [--default] | hosts check [NAME] [--json] | hosts remove NAME"
        )
    end
  end

  defp host_line(host),
    do: "#{host["name"]} #{host["ssh"]}:#{host["dir"]}#{if host["default"], do: " (default)"}"

  defp env(context), do: Keyword.get_lazy(context, :env, &System.get_env/0)

  defp state_memory(opts) do
    dir = opts[:dir] || Mix.raise("state memory: give --dir PATH, the memory directory")
    unless File.dir?(dir), do: Mix.raise("state memory: #{dir} is not a directory")
    root = cwd()
    lanes = Enum.map(Lagrange.Loop.Orchestrator.list(root, kind: "lane"), & &1.key)

    case Lagrange.Loop.State.Memory.list(dir, Lagrange.Loop.State.Memory.names(root, lanes)) do
      [] -> Mix.shell().info("state memory: #{dir} holds no memory file")
      lines -> Enum.each(lines, fn line -> Mix.shell().info(line) end)
    end
  end

  defp stores! do
    root = Gatehouse.Config.root()
    config = Gatehouse.Config.read(root)
    extensions = Enum.uniq([Lagrange.Loop.Config | Keyword.get(config, :extensions, [])])

    case Gatehouse.Store.rows(root, config: Keyword.put(config, :extensions, extensions)) do
      {:ok, rows} -> rows
      {:error, duplicates} -> Mix.raise("state:\n" <> Enum.join(duplicates, "\n"))
    end
  end

  defp state_check do
    stores!()

    case Lagrange.Loop.State.check(Lagrange.Loop.State.rows()) do
      [] -> Mix.shell().info("state: every writer has a class and a home")
      failures -> Mix.raise("state check:\n" <> Enum.join(failures, "\n"))
    end
  end

  defp ledger_list(opts) do
    case Lagrange.Loop.Orchestrator.list(cwd(), Keyword.take(opts, [:kind, :person])) do
      [] -> Mix.shell().info("the ledger holds no entry")
      entries -> Enum.each(entries, &Mix.shell().info(Lagrange.Loop.Orchestrator.line(&1)))
    end
  end

  defp ledger_repeats(opts) do
    root = cwd()
    after_n = Lagrange.Loop.Config.load(root)[:orchestrator][:delegate_after]

    shapes =
      for shape <- Lagrange.Loop.Orchestrator.repeats(root, opts[:days] || 14),
          do: Map.put(shape, :delegate, shape.count >= after_n)

    cond do
      opts[:json] ->
        Mix.shell().info(JSON.encode!(shapes))

      shapes == [] ->
        Mix.shell().info("no decision of the orchestrator repeats")

      true ->
        for s <- shapes do
          mark = if s.delegate, do: " delegate", else: ""

          Mix.shell().info(
            "#{s.count}\t#{s.command} #{s.subject} #{s.class}#{mark}\t#{Enum.join(s.keys, ", ")}"
          )
        end
    end
  end

  defp brief(opts, profile) do
    root = cwd()
    brief = Lagrange.Loop.Orchestrator.brief(root, Keyword.take(opts, [:base]))

    if !opts[:read_only],
      do:
        Lagrange.Loop.ClientHandoff.register(
          root,
          Lagrange.Env.get("LAGRANGE_SESSION_ID"),
          Keyword.take(opts, [:base])
        )

    opening =
      if opts[:opening] do
        context = Keyword.take(Process.get(@context, []), [:host_cmd, :env])
        Lagrange.Loop.Opening.build(root, profile, context ++ Keyword.take(opts, [:base]))
      end

    json = %{body: brief.body, state_hash: brief.hash, presence: brief.presence}

    cond do
      opts[:json] && opening -> Mix.shell().info(JSON.encode!(Map.put(json, :opening, opening)))
      opts[:json] -> Mix.shell().info(JSON.encode!(json))
      opening -> Mix.shell().info(brief.text <> "opening: " <> JSON.encode!(opening))
      true -> Mix.shell().info(String.trim_trailing(brief.text))
    end
  end

  # `coding-loop/FR-198`: `--check` answers from the facts the session
  # reports; otherwise the hand-off writes `next:<person>` and prints the
  # state hash and the resume command.
  defp handoff(opts) do
    root = cwd()
    base = Keyword.take(opts, [:base])

    if opts[:check] do
      facts = %{
        compacted: opts[:compacted] == true,
        context_tokens: opts[:context_tokens],
        since:
          since!(opts[:since]) ||
            Lagrange.Loop.ClientHandoff.started_at(root, Lagrange.Env.get("LAGRANGE_SESSION_ID"))
      }

      {_due, line} = Lagrange.Loop.ClientHandoff.check(root, facts, base)
      Mix.shell().info(line)
    else
      reason = opts[:reason] || Mix.raise("handoff: --reason R is required, or --check")
      next = opts[:next] || Mix.raise("handoff: --next TEXT is required, or --check")

      case Lagrange.Loop.ClientHandoff.hand_off(root, reason, next, base) do
        {:ok, %{hash: hash, resume: resume}} ->
          Mix.shell().info("state-hash: #{hash}\nresume: #{resume}")

        {:error, reason} ->
          Mix.raise("handoff: " <> reason)
      end
    end
  end

  # `coding-loop/FR-753`, `coding-loop/FR-754`: the person's windows.
  defp window(rest, opts) do
    root = cwd()
    base = Keyword.take(opts, [:base])
    facts = %{compacted: opts[:compacted] == true, context_tokens: opts[:context_tokens]}

    result =
      case {rest, opts[:check]} do
        {[], true} ->
          {_due, line} = Lagrange.Loop.Window.check(root, facts, base)
          {:ok, [line]}

        {["open"], _} ->
          with {:ok, event} <- Lagrange.Loop.Window.open(root, facts, base),
               do: {:ok, Lagrange.Loop.Window.brief_lines(event.data["person"]) |> Enum.take(1)}

        {["close"], _} ->
          Lagrange.Loop.Window.close(root, opts[:note], facts, base)

        _ ->
          Mix.raise("usage: mix lagrange.loop window open|close [--note TEXT] | window --check")
      end

    case result do
      {:ok, lines} -> Enum.each(lines, fn line -> Mix.shell().info(line) end)
      {:error, reason} -> Mix.raise("window: " <> reason)
    end
  end

  defp since!(nil), do: nil

  defp since!(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _offset} -> at
      _ -> Mix.raise("handoff: --since #{inspect(text)} is not an ISO 8601 time")
    end
  end

  defp claim(change) do
    root = cwd()
    branch = branch!(root)

    case Lagrange.Loop.Claims.claim(root, change, branch) do
      :ok -> Mix.shell().info("#{change} is claimed by #{branch}")
      {:taken, holder} -> Mix.raise("#{change} is claimed by #{holder}")
      :error -> Mix.raise("no claim taken: remote did not answer")
    end
  end

  # A forced release drops whoever holds the claim, so it names no claimant
  # and needs no branch: it works from a detached checkout too.
  defp release(change, force?) do
    root = cwd()
    branch = if force?, do: "release --force", else: branch!(root)

    case Lagrange.Loop.Claims.release(root, change, branch, force?) do
      :ok -> Mix.shell().info("#{change} is not claimed")
      {:dropped, holder} -> Mix.shell().info("dropped the claim on #{change} held by #{holder}")
      {:taken, holder} -> Mix.raise("#{change} is claimed by #{holder}, not #{branch}")
      :error -> Mix.raise("no claim dropped: remote did not answer")
    end
  end

  defp branch!(root) do
    case Git.run!(root, ["rev-parse", "--abbrev-ref", "HEAD"]) do
      "HEAD" -> Mix.raise("detached HEAD names no branch to claim for; check out a branch first")
      branch -> branch
    end
  end

  defp limits(opts, profile) do
    case opts[:turns] do
      nil -> :ok
      "none" -> steer_limits(nil, opts)
      n -> steer_limits(String.to_integer(n), opts)
    end

    case Lagrange.Loop.Limits.turns() do
      nil ->
        n =
          Lagrange.Loop.Limits.limit(
            path: System.get_env("PATH", ""),
            run_memory: profile.run_memory
          )

        Mix.shell().info(
          "turns: #{n} (default: the smaller of the cores and the memory runs may hold over run_memory)"
        )

      n ->
        Mix.shell().info("turns: #{n}")
    end
  end

  defp steer_limits(turns, opts) do
    case Lagrange.Loop.Steer.limits(cwd(), turns, steer(opts)) do
      {:ok, :applied, subject} ->
        Mix.shell().info("limits at rev #{subject.rev}")

      {:ok, :already_applied, subject} ->
        Mix.shell().info("limits already applied at rev #{subject.rev}")

      {:error, reason} ->
        Mix.raise(reason)
    end
  end

  # `coding-loop/FR-355`, `coding-loop/FR-356`: one reactor pass over the verdict stream, then the idle check.
  defp react do
    root = cwd()

    for {key, what} <- Lagrange.Loop.VerdictReact.pass(root: root) do
      case what do
        {:error, reason} ->
          Mix.shell().error("#{key}: not acted, retried next pass: #{inspect(reason)}")

        text ->
          Mix.shell().info("#{key}: #{text}")
      end
    end

    for alert <- Lagrange.Loop.IdleRedAlarm.check(root: root),
        do: Mix.shell().info("alerted #{alert.key}: #{alert.text}")
  end

  defp gc_rehearsals(opts) do
    rows =
      if opts[:dry_run],
        do: Lagrange.Loop.Rehearsal.leftovers(),
        else: Lagrange.Loop.Rehearsal.purge()

    verb = if opts[:dry_run], do: "would remove", else: "removed"

    for {resource, group} <- Enum.group_by(rows, &elem(&1, 0)) |> Enum.sort() do
      Mix.shell().info(
        "#{verb} #{length(group)} #{Ash.Resource.Info.short_name(resource)} rows of rehearsals"
      )
    end

    if rows == [], do: Mix.shell().info("no rehearsal rows to remove")
  end

  defp gc(opts, profile) do
    root = cwd()
    base = Lagrange.Loop.Land.branch_of(root, opts[:base] || Gatehouse.Base.ref(root))
    pool = HostProfile.pool(profile)
    ttl = Lagrange.Loop.Config.load(root)[:worktree_ttl_days]
    actions = Lagrange.Loop.Gc.plan(root, base, slots: pool && pool.dir, ttl_days: ttl)

    accounts =
      for a <- (profile && profile.accounts) || [], user = Map.get(a, :user), do: user

    {done, failed} =
      if opts[:dry_run] do
        {actions, []}
      else
        %{done: done, failed: failed} =
          Lagrange.Loop.Gc.apply(root, actions, accounts: accounts)

        {done, failed}
      end

    verb = if opts[:dry_run], do: "would remove", else: "removed"
    removal? = fn a -> elem(a, 0) in [:worktree, :aged, :slot, :branch] end

    for action <- actions, not removal?.(action) or action in done do
      Mix.shell().info(
        case action do
          {:worktree, path} ->
            "#{verb} worktree #{path}"

          {:aged, path, branch} ->
            "#{verb} worktree #{path} (older than #{ttl} days; changes saved on refs/loop-attic/#{branch}, branch kept)"

          {:slot, path, base} ->
            "#{if opts[:dry_run], do: "would return", else: "returned"} slot #{path} detached at #{base}"

          {:branch, b} ->
            "#{verb} branch #{b}"

          {:unclean, path} ->
            "unclean: worktree #{path} has uncommitted changes (kept)"

          {:interrupted, id} ->
            "interrupted: loop #{id} (its runner is gone; kept)"

          {:parked, run, id, ask} ->
            "parked: run #{run} of loop #{id} waits on: #{ask} (kept)"
        end
      )
    end

    if actions == [], do: Mix.shell().info("nothing to remove")

    for {wt, files} <- failed, {file, owner} <- files do
      Mix.shell().info("cannot remove #{file} (owner #{owner}); worktree #{wt} kept whole")
    end

    if failed != [],
      do: Mix.raise("gc could not remove #{length(failed)} worktree(s): files of other owners")
  end

  defp setup(profile) do
    repo = Lagrange.Loop.Repo
    {:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex])
    env = HostProfile.os_env()

    case Lagrange.Loop.Database.resolve(profile.given[:database], env)
         |> Lagrange.Loop.Database.prepare(env) do
      {:ok, lines} -> Enum.each(lines, fn line -> Mix.shell().info(line) end)
      {:error, reason} -> Mix.raise(reason)
    end

    case repo.__adapter__().storage_up(repo.config()) do
      :ok -> :ok
      {:error, :already_up} -> :ok
      {:error, reason} -> Mix.raise("could not create the loop's database: #{inspect(reason)}")
    end

    path = Application.app_dir(:lagrange_loop, "priv/repo/migrations")
    with_repo(fn -> Ecto.Migrator.run(repo, path, :up, all: true) end)
    Mix.shell().info("the loop's database is ready")

    case ServiceUnit.write(profile, HostProfile.os_env()) do
      {:ok, _unit, lines} -> Enum.each(lines, fn line -> Mix.shell().info(line) end)
      {:error, reason} -> Mix.raise(reason)
    end

    if line = Lagrange.Loop.PrepareSigns.line(cwd()), do: Mix.shell().info(line)
  end

  # The runner's commands act as `GATEHOUSE_ACTOR=runner` for as long as they run, and the
  # variable is restored as they return, raise or exit: a test that runs the task in the same
  # node never leaves the actor set for the tests after it.
  defp as_runner(fun) do
    before = System.get_env("GATEHOUSE_ACTOR")
    System.put_env("GATEHOUSE_ACTOR", "runner")

    try do
      fun.()
    after
      if before,
        do: System.put_env("GATEHOUSE_ACTOR", before),
        else: System.delete_env("GATEHOUSE_ACTOR")
    end
  end

  defp with_repo(fun) do
    {:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex, :ash])

    if !Process.whereis(Lagrange.Loop.Repo) do
      {:ok, _} = Supervisor.start_link([Process.get(@repo_child)], strategy: :one_for_one)
    end

    fun.()
  end

  defp status(profile, opts) do
    root = cwd()
    Lagrange.Loop.Inbox.withdraw(root, root)

    if opts[:json],
      do:
        Mix.shell().info(
          JSON.encode!(
            Map.put(
              Status.json(root, profile),
              "orchestrators",
              length(Lagrange.Loop.Mcp.present(root))
            )
          )
        ),
      else:
        Mix.shell().info(
          revs(root) <> Lagrange.Loop.Mcp.line(root) <> "\n\n" <> Status.report(root, profile)
        )
  end

  # `coding-loop/FR-207`: the rev a steering command carries.
  defp revs(root) do
    revs = Lagrange.Loop.Steer.revs(root)
    "Rev: " <> Enum.map_join(revs, ", ", fn {subject, rev} -> "#{subject} #{rev}" end) <> "\n\n"
  end

  defp loop(changes, opts, profile) do
    with_repo(fn ->
      agent_opts = if cli = opts[:agent_cli], do: [executable: cli], else: []

      cwd()
      |> Runner.run(
        changes,
        Keyword.take(opts, [:base, :from, :model]) ++
          [
            agent_opts: agent_opts,
            profile: profile,
            progress: &say/1,
            restart: fn -> restart(changes, opts) end
          ]
      )
      |> report()
    end)
  end

  # `coding-loop/FR-1504`: the run again, in a new BEAM on the dependencies `deps.get` fetched.
  defp restart(changes, opts) do
    argv =
      ["lagrange.loop", "run"] ++
        OptionParser.to_argv(Keyword.take(opts, [:base, :from, :model, :agent_cli])) ++ changes

    {_, code} =
      System.cmd("mix", argv, cd: cwd(), into: IO.stream(), stderr_to_stdout: true)

    exit({:shutdown, code})
  end

  defp started(opts, profile) do
    with_repo(fn ->
      agent_opts = if cli = opts[:agent_cli], do: [executable: cli], else: []

      cwd()
      |> Watch.run_started(
        opts[:loop],
        Keyword.take(opts, [:base, :model]) ++
          [agent_opts: agent_opts, profile: profile, progress: &say/1]
      )
      |> report()
    end)
  end

  defp report({:refused, reasons}),
    do: Mix.raise("the loop refused to start:\n" <> Enum.map_join(reasons, "\n", &"- #{&1}"))

  defp report({:ok, outcome, loop}) do
    Mix.shell().info(
      "loop #{loop.id}: #{outcome}; see mix lagrange.loop log #{String.slice(loop.id, 0, 8)}"
    )

    if outcome == :failed, do: log(String.slice(loop.id, 0, 8))
    code = Runner.exit_code(outcome)
    if code != 0, do: exit({:shutdown, code})
  end

  defp report(_crashed), do: exit({:shutdown, 1})

  defp say(line), do: Mix.shell().info(line)

  defp dry_run(changes, opts) do
    Mix.shell().info(Lagrange.Loop.Plan.text(cwd(), changes, Keyword.take(opts, [:base, :model])))
  end

  defp log(prefix) do
    case Log.text(cwd(), prefix) do
      {:ok, text} -> Mix.shell().info(text)
      {:error, reason} -> Mix.raise(reason)
    end
  end

  # `coding-loop/FR-461`: the decision is recorded and the watch delivers it.
  defp answer(run, text, opts) do
    root = cwd()

    case Lagrange.Loop.Decide.decide(root, {:run, run}, text, actor(opts)) do
      {:ok, :decided, _} ->
        Mix.shell().info("run #{run}: answer recorded; the watch resumes it")

        if !Watch.watching?(root),
          do:
            Mix.shell().info(
              "no watch is live: the answer is kept until mix lagrange.loop watch runs"
            )

      {:ok, :already_applied} ->
        Mix.shell().info("run #{run}: already applied")

      {:error, reason} ->
        Mix.raise(reason)
    end
  end

  # `coding-loop/FR-462`: the watch's delivery unit of a recorded answer.
  defp deliver(run, opts, profile) do
    agent_opts = if cli = opts[:agent_cli], do: [executable: cli], else: []

    runner =
      Keyword.merge(
        [agent_opts: agent_opts, profile: profile],
        Keyword.get(Process.get(@context, []), :runner) || []
      )

    case Lagrange.Loop.Delivery.deliver(cwd(), run, runner) do
      {:ok, outcome} -> Mix.shell().info("run #{run}: #{outcome}")
      {:error, reason} -> Mix.shell().info("run #{run}: #{reason}")
    end
  end

  # `decide ID ANSWER` (`coding-loop/FR-206`): an inbox item by its id, else
  # a parked run's ask.
  defp decide(id, answer, opts) do
    if Lagrange.Loop.Decide.target(cwd(), id) == {:run, id} do
      answer(id, answer, opts)
    else
      case Lagrange.Loop.Decide.decide(cwd(), {:item, id}, answer, actor(opts)) do
        {:ok, :decided, _} -> Mix.shell().info("item #{id}: decided #{answer}")
        {:ok, :already_applied} -> Mix.shell().info("item #{id}: already applied")
        {:error, reason} -> Mix.raise(reason)
      end
    end
  end

  defp escalate(id, opts) do
    root = cwd()

    case Lagrange.Loop.Decide.escalate(root, Lagrange.Loop.Decide.target(root, id), actor(opts)) do
      {:ok, _item} -> Mix.shell().info("#{id}: addressed to the person")
      {:error, reason} -> Mix.raise(reason)
    end
  end

  # `--by rule:NAME` (`coding-loop/FR-381`): a rule acts with the
  # orchestrator's reach and is recorded under its own name.
  defp actor(opts) do
    case opts[:by] do
      "rule:" <> _ = rule -> [by: :orchestrator, person: rule, surface: surface()]
      "orchestrator" -> [by: :orchestrator, surface: surface()]
      _ -> [by: :person, surface: surface()]
    end
  end

  # The drafts among `names` that wait for approval are decided one at a
  # time first (`coding-loop/FR-206/S5`): an approval another client already
  # won is refused, and only the winners and the other names reach the one
  # approval commit. A failed commit clears the winners' decisions.
  defp approve(names, opts) do
    root = cwd()
    head = Git.run!(root, ["rev-parse", "HEAD"])
    view = Watch.view(root, head, [])

    drafts =
      for r <- Watch.read(view, Gatehouse.OpenSpec.settings(view)),
          r.state == :awaiting_approval,
          into: %{},
          do: {r.id, r}

    targets =
      for name <- names, r = drafts[name] do
        version =
          case Git.run(root, ["rev-parse", "HEAD:openspec/changes/#{name}/proposal.md"]) do
            {:ok, blob} -> String.trim(blob)
            _ -> head
          end

        addressee = if r.person == [], do: "orchestrator", else: "person"
        {name, {:approval, name, version}, addressee}
      end

    won =
      Enum.reduce(targets, [], fn {name, target, addressee}, won ->
        decide_opts = actor(opts) ++ [addressee: addressee, effect: fn _, _ -> :ok end]

        case Lagrange.Loop.Decide.decide(root, target, "approve", decide_opts) do
          {:ok, :decided, _} ->
            [target | won]

          refused ->
            Enum.each(won, &Lagrange.Loop.Decide.undecide(root, &1))

            reason =
              if refused == {:ok, :already_applied}, do: "already applied", else: elem(refused, 1)

            Mix.raise("#{name}: #{reason}")
        end
      end)

    by = if b = opts[:by], do: ["--by", b], else: []

    try do
      Mix.Task.rerun("gatehouse.openspec.approve", names ++ by ++ ["--commit"])
    rescue
      error ->
        Enum.each(won, &Lagrange.Loop.Decide.undecide(root, &1))
        reraise error, __STACKTRACE__
    end
  end
end
