defmodule Mix.Tasks.Lagrange.Loop do
  use Boundary, classify_to: Lagrange.Loop
  @shortdoc "Runs an OpenSpec change through the coding loop"
  @moduledoc """
  Runs a product's OpenSpec change through the coding loop.

  #{Lagrange.Loop.Commands.usage_block()}

  `watch` reads the base every `loop: [interval:]` seconds (`--interval`
  overrides); `--once` reads it once and runs what it starts to the end.
  `run` takes `--base REF`, `--from LOOP` (continue on that loop's branches),
  `--model NAME` and `--agent-cli PATH` (default `claude`); `--unit` starts
  the loop in the transient unit a watch start gives it and returns
  (`coding-loop/FR-662`); `--loop LOOP` runs the loop the watch started. It
  exits 0 converged, 10 waiting on a person,
  12 stalled, 16 refused for gaming, 20 harness fault, and 1 when it refuses
  to start.

  `raise DEP` (`platform/FR-317`) moves the pin of the git dependency DEP to
  the `green` of DEP's mirror, else its `main`, or `--to SHA`, in the lane
  `lane/pin-DEP-SHORT`, and hands a green lane to the mirror's `land:
  [intake:]` prefix, else to the land queue. A pin's raise mode decides who
  starts it: `after_green_main` the watch, once the target moves past the pin
  (`coding-loop/FR-625`), `manual` only this command. A red raise keeps the
  old pin and one `pin-raise:DEP` item naming the target, the failed step and
  its last lines, and the watch does not retry that target; a green raise
  closes the item.

  `loop: [standing:]` names the asks the owner leaves to the loop
  (`coding-loop/FR-469`, `coding-loop/FR-470`): `overflow: :split` splits
  an overflow by a planner turn, `base_moved: :merge` lets one agent turn
  resolve a base conflict no rule resolves, `reserve:` (default
  `[:critical]`) keeps every ask of those radii and `split_depth:`
  (default 2) bounds the splits. Unset, every value is `:ask`; `status`
  prints the setting.

  Every command first reads the host profile (`coding-loop/FR-140`), the file
  `LAGRANGE_LOOP_HOST` names or `$XDG_CONFIG_HOME/lagrange/loop_host.exs`, and
  refuses a key a host may not set. The database is
  `LAGRANGE_LOOP_DATABASE_URL`, else the profile's `database`, else an
  `ecto://localhost/lagrange_loop` that answers, else the loop's own Postgres,
  which `setup` starts from `priv/compose.yaml` (`coding-loop/FR-758`).

  `answer`, `release --force`, `pause`, `resume`, `stop` and `run` without
  `--loop` or `--dry-run` each record an `intervention` event that `metrics`
  counts (`coding-loop/FR-275`); `stop` once the unit is confirmed stopped.
  `answer --by rule:NAME` is a rule's answer, not an intervention; the watch's
  `resume` of a run parked on an orphan ask is `rule:orphaned`
  (`coding-loop/FR-381`). `answer` only records the decision
  (`coding-loop/FR-461`); each watch tick delivers it in the unit
  `lagrange-answer-<run8>` by the hidden `deliver RUN` (`coding-loop/FR-462`),
  and `log RUN` shows the outcome. `metrics` opens with the base's dependency
  chains beside their ceilings, under `chains` with `--json`
  (`coding-loop/FR-493`).

  `stop --loop ID` (`coding-loop/FR-395`) stops the live loop whose id starts
  with `ID`, keeps its worktree and commits, and finishes it `stopped`; the
  host's claim stays unless `--release`, and `--hold CHANGE` keeps the watch
  off CHANGE until `resume --change CHANGE` (`coding-loop/FR-396`).

  `resume --change NAME` also hands NAME back to the watch
  (`coding-loop/FR-609`) when no loop of it is live and its newest code loop
  ended `failed` or `stalled`: a `handed_back` event goes on that loop, and the
  watch starts NAME again from its branch, within its usual limits, locks,
  holds and claims. It prints the loop handed back, or why there was none. The
  hand-back counts for one start.

  `ledger` writes and reads the orchestrator ledger (`coding-loop/FR-196`):
  KIND is `lane`, `merge`, `decision` or `plan`, TEXT at most 280 characters,
  and a `decision` is never edited. `brief --orchestrator` prints the loops,
  lanes, merge queue, waiting items, notices, holds, open plan and latest
  decisions, capped at `loop: [orchestrator: [brief_bytes:]]`, then a
  `state-hash:` line and the presence line; `--json` prints one object, and
  `--read-only` writes nothing, not even the hand-off hook's client file.

  `handoff --check` answers `due: compaction`, `due: context`, `due: landings`
  or `due: none` with its figures (`coding-loop/FR-198`), from `--compacted`,
  `--context-tokens N` and `--since TIME` (default: the session's first
  `brief`); `loop: [orchestrator: [handoff:]]` holds the triggers. `handoff
  --reason R --next TEXT` writes the `plan` entry `next:<person>`, then prints
  the `state-hash:` and the `resume:` command that starts a fresh session. It
  is refused to a coder or the runner.

  `window open` opens the person's next window at `--context-tokens N`,
  `window --check` answers `due: window` or `due: none` (`coding-loop/FR-753`),
  and `window close [--note TEXT]` prints, records and closes the window's
  figures and objectives and opens the next (`coding-loop/FR-754`,
  `coding-loop/FR-757`); open and close are refused to a coder or the runner.

  `state classes` prints the store register of `Gatehouse.Store` with the
  loop's rows from `priv/state_classes.tsv` (`coding-loop/FR-228`,
  `coding-loop/FR-705`); `state check` exits non-zero naming a store id
  contributed twice, a ledger or orchestrator-skill writer with no row, a
  `run` kind outside the loop store, and a view written by other than its
  renderer. `state memory --dir PATH` lists each memory file of PATH from its
  name and front matter: a `user` or `feedback` file stays, and a `project`
  file or one naming a change, lane or branch is listed with its home and the
  command that moves it (`coding-loop/FR-231`). It moves nothing.

  `view decisions` and `view queue` render the ledger's decisions and merge
  entries to their files in the orchestrator's directory (or `--out PATH`)
  behind a header holding the body's hash (`coding-loop/FR-230`); `view
  --check` prints `drifted` with the first differing line of a file edited by
  hand.

  `import decisions PATH` appends each row of a decision log file (date,
  session, repo, what, why, evidence, undo) not yet in the ledger, keyed by
  its hash, and prints the rows imported, skipped, cut and dropped
  (`coding-loop/FR-232`).

  Every command that acts (`answer`, `approve`, `decide`, `escalate`,
  `priority`, `pause`, `resume`, `claim`, `release`, `plan`, `limits --turns`
  and `run` without `--loop` or `--dry-run`) and every ledger write records
  the person (`LAGRANGE_PERSON`, else the Unix account), the surface (`cli`)
  and `LAGRANGE_SESSION_ID` (`coding-loop/FR-197`); `log --person NAME` lists
  them. A ledger write is refused under `GATEHOUSE_ACTOR` `agent` or `runner`.

  `priority`, `limits --turns` and `ledger put` on a known key steer with a
  version (`coding-loop/FR-207`): `--rev R`, the `rev` read in `brief` or
  `status`, applies only at that `rev`, else it is refused as `stale` with the
  subject's `rev`, value, person and time and a `steer_stale` event; the same
  person's repeat one `rev` behind reports `already applied`. `--by
  orchestrator` requires `--rev`.

  `answer`, `decide`, `escalate` and `approve` of a planned draft decide their
  item once (`coding-loop/FR-206`): the first valid act wins, the same
  person's repeat reports `already applied`, and any other later act is
  refused with `already decided by NAME at TIME` and an `item_conflict` event.
  `--by orchestrator` may not decide an item addressed to the person unless
  the estate's `person_delegate:` delegates it (`coding-loop/FR-10302`).

  `approve` on a detached `HEAD` puts its commit on `approve/<sha8>`, pushes
  that branch to the base's remote and checks out the earlier commit again
  (`coding-loop/FR-730`); with no such remote it refuses before deciding
  anything (`coding-loop/FR-732`). In a watch's repository root it makes that
  commit in a detached checkout of the remote's fetched base, removed afterwards
  (`coding-loop/FR-10193`).

  `setup` creates and migrates the database and writes the OS service unit of
  the profile's `service` (`coding-loop/FR-141`): a `launchd` user agent, a
  `systemd` user unit, or nothing for `none`, running `mix lagrange.loop
  watch` in this checkout. It prints the unit's path and the command that
  enables it, and never enables it. With no `loop: [prepare:]` it prints the
  one the product's assets call for (`coding-loop/FR-654`). `migrate` applies
  the pending loop migrations of this code alone, as a runtime switch does
  before it points the unit at new code (`coding-loop/FR-10319`).

  `mcp` serves every other command but `setup` as one MCP tool on standard
  input and output (`coding-loop/FR-009`, `Lagrange.Loop.Mcp`), recording its
  acts on the `mcp` surface with their actor, `person` or, under `--by
  orchestrator`, `orchestrator`. While a server runs, `status` names an
  orchestrator present.
  """
  use Mix.Task

  require Ash.Query

  alias Lagrange.Loop.{Claims, CodeIdentity, Git, HostProfile, Log, Runner, ServiceUnit}
  alias Lagrange.Loop.{Status, Watch}
  alias Lagrange.Loop.Steward.HoldEvents

  @repo_child :lagrange_loop_repo_child
  @context :lagrange_loop_context
  @scoped "LAGRANGE_LOOP_SCOPED"
  @pool_sizes %{run: 2, watch: 4, command: 2}
  @stall_bounds [queue_target: 20_000, timeout: 60_000]

  @impl Mix.Task
  def run(["help" | names]),
    do: Mix.shell().info(Lagrange.Loop.Commands.help(List.first(names)))

  def run(args), do: command(args, [])

  # `coding-loop/FR-509`: configures the apps without compiling the
  # project's own sources, and without its consolidated protocols, which
  # may predate the dependencies Mix compiled to find this task. The
  # project's `runtime.exs` stays unread: it may call a function its last
  # build lacks, and the loop takes no setting from it.
  defp configure do
    case Mix.Task.run("compile", ["--no-compile", "--no-validate-compile-env"]) do
      :noop -> :ok
      _ -> unconsolidate(Mix.Project.consolidation_path())
    end

    absent_expressions()
  end

  # Ash compiles the product's `custom_expressions` into its filter; one the
  # product's last build does not hold answers no name in the loop.
  defp absent_expressions do
    for module <- Application.get_env(:ash, :custom_expressions, []),
        not Code.ensure_loaded?(module) do
      Module.create(module, quote(do: def(name, do: nil)), Macro.Env.location(__ENV__))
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
  # `cli`), with `:runner` merged into the options of a run `answer` resumes
  # and `:db_wait` (`:connect`, `:now`, `:sleep`) the seams of the wait for
  # the loop database; `:path` where `systemctl` and `systemd-run` are found
  # (default `PATH`) and `:every`, the milliseconds between reads of the room;
  # `read_only: true` when the paths are loaded already.
  @spec command([String.t()], keyword()) :: term()
  def command(args, context) do
    Process.put(@context, context)
    {opts, rest, invalid} = OptionParser.parse(args, strict: Lagrange.Loop.Commands.types())
    switches!(List.first(rest), opts, invalid)
    lifts!(opts)
    event!(opts)
    orchestrator_lift!(rest, opts)

    if !context[:read_only],
      do: Lagrange.Loop.BuildLock.report(Mix.Project.build_path(), &configure/0)

    staging = opts[:staging] == true
    unprioritized = opts[:unprioritized] == true
    steward = opts[:steward] == true
    check = opts[:check] == true
    stream = opts[:stream]
    stale = opts[:stale] == true
    cause = opts[:cause]
    runs = opts[:runs]
    wait = opts[:wait]
    change = opts[:change]
    train = opts[:train] == true
    held_target = held_target(opts)
    provider = opts[:provider]
    holder = opts[:holder]
    branch = opts[:branch]
    orchestrator = opts[:orchestrator] == true
    profile = HostProfile.load!(cwd())

    staged =
      if opts[:repo] && hd(rest ++ [nil]) in ~w(pause resume log),
        do: named!(opts, profile),
        else: cwd()

    if rest == ["resume"], do: not_an_agent!()
    Process.put(@repo_child, repo_child(rest, opts))
    if started?(rest, opts), do: with_repo(&migrate_pending!/0, :unchecked)
    if command = intervention(rest, opts), do: with_repo(fn -> intervene(command, by(opts)) end)
    if act = act(rest, opts), do: with_repo(fn -> record_act(act, opts) end)
    person = opts[:person]
    matching = matching(opts[:match])

    case rest do
      ["setup"] ->
        setup(profile)

      ["migrate"] ->
        :ok

      ["mcp"] ->
        with_repo(&mcp/0, :unchecked)

      ["run" | [_ | _] = changes] ->
        cond do
          opts[:dry_run] -> dry_run(changes, opts)
          opts[:unit] -> with_repo(fn -> run_unit(changes, opts) end)
          opts[:loop] -> as_runner(fn -> started(opts, profile) end)
          true -> hand_run(changes, opts, profile)
        end

      ["doctor"] ->
        with_repo(fn -> doctor(opts, profile) end)

      ["status"] ->
        with_repo(fn -> status(profile, opts) end)

      ["forecast"] ->
        with_repo(fn -> forecast(opts) end)

      ["log"] when staging ->
        with_repo(fn -> Mix.shell().info(Lagrange.Loop.Staging.log(staged)) end)

      ["log"] when is_binary(person) ->
        with_repo(fn -> acts(person) end)

      ["log" | prefix] ->
        with_repo(fn -> log(List.first(prefix)) end)

      ["answer", text] when is_binary(runs) and is_nil(cause) ->
        with_repo(fn -> answer_runs(runs, text, opts) end)

      ["answer", text] when is_binary(cause) ->
        with_repo(fn -> answer_cause(cause, text, opts) end)

      ["answer" | [_, _ | _] = args] when is_nil(cause) and is_nil(runs) ->
        with_repo(fn -> answer(args, opts, profile) end)

      ["deliver", run] ->
        with_repo(fn -> as_runner(fn -> deliver(run, opts, profile) end) end)

      ["watch"] ->
        with_repo(fn -> as_runner(fn -> watch(opts, profile) end) end)

      ["plan", "add", id] ->
        with_repo(fn -> plan_add(id, opts) end)

      ["plan", "done", id] ->
        with_repo(fn -> plan_done(id) end)

      ["plan", "list"] ->
        with_repo(fn -> plan_list(opts) end)

      ["plan", change] ->
        with_repo(fn -> as_runner(fn -> plan(change, opts, profile) end) end)

      ["roadmap"] ->
        Mix.Task.rerun("gatehouse.openspec.roadmap", if(opts[:json], do: ["--json"], else: []))

      ["approve" | [_ | _] = names] ->
        with_repo(fn -> approve(names, opts) end)

      ["decide" | args] when is_map_key(matching, :kind) ->
        with_repo(fn -> decide_match(matching, args, opts) end)

      ["decide" | [_, _ | _] = args] ->
        with_repo(fn -> decide(args, opts, profile) end)

      ["escalate", id] ->
        with_repo(fn -> escalate(id, opts) end)

      ["withdraw", run] ->
        with_repo(fn -> withdraw(run, opts) end)

      ["priority" | [_ | _] = args] ->
        with_repo(fn -> priority(args, opts) end)

      ["hold" | [_ | _] = changes] ->
        with_repo(fn -> file_hold(changes, opts) end)

      ["unhold" | [_ | _] = changes] ->
        with_repo(fn -> file_unhold(changes, opts) end)

      ["follow", name] ->
        with_repo(fn -> follow(name, opts) end)

      ["inbox"] when is_integer(wait) ->
        with_repo(fn -> inbox_wait(wait, opts) end)

      ["inbox"] ->
        with_repo(fn -> inbox(opts) end)

      ["health"] ->
        with_repo(fn -> health(opts, profile) end)

      ["drill", fault] ->
        with_repo(fn -> drill(fault, opts) end)

      ["vitals", "acted", key] ->
        with_repo(fn -> vitals_acted(key, opts) end)

      ["vitals"] ->
        with_repo(fn -> vitals(opts) end)

      ["sweep"] ->
        sweep(opts)

      ["metrics"] ->
        with_repo(fn ->
          cond do
            opts[:waste] -> waste_metrics(opts)
            opts[:tokens] -> token_metrics(opts)
            opts[:gate_time] -> gate_time_metrics(opts)
            opts[:no_edit] -> no_edit_metrics(opts)
            opts[:autonomy] -> autonomy_metrics(opts)
            opts[:by_change] -> change_metrics(opts)
            true -> metrics(opts)
          end
        end)

      ["prepared"] ->
        with_repo(fn -> prepared(opts) end)

      ["deploy"] when staging ->
        with_repo(fn -> as_runner(fn -> deploy_staging(opts) end) end)

      ["after_landing"] ->
        with_repo(fn -> after_landing(opts) end)

      ["pause"] when provider != nil ->
        provider_pause(opts, profile)

      ["resume"] when provider != nil ->
        provider_resume(opts, profile)

      ["limits", name, n] ->
        provider_limits(name, n, opts, profile)

      ["pause"] when steward ->
        with_repo(fn -> pause_steward(opts) end)

      ["resume"] when steward ->
        with_repo(fn -> resume_steward(opts) end)

      ["pause"] when staging ->
        with_repo(fn -> pause_staging(staged, opts) end)

      ["resume"] when staging ->
        with_repo(fn -> resume_staging(staged, opts) end)

      ["resume"] when stream != nil ->
        with_repo(fn -> resume_stream(opts) end)

      ["resume"] when change != nil ->
        with_repo(fn -> resume_change(opts) end)

      ["pause"] when held_target != nil ->
        with_repo(fn -> pause_target(held_target, opts) end)

      ["resume"] when held_target != nil ->
        with_repo(fn -> resume_target(held_target, opts) end)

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

      ["checkin"] ->
        with_repo(fn -> checkin(opts, profile) end)

      ["digest"] ->
        with_repo(fn -> digest(opts) end)

      ["push"] ->
        with_repo(fn -> push(opts) end)

      ["gc"] ->
        with_repo(fn ->
          if opts[:rehearsals], do: gc_rehearsals(opts), else: gc(opts, profile)
        end)

      ["react"] ->
        with_repo(fn -> react() end)

      ["steward"] when check ->
        steward_check()

      ["steward"] ->
        with_repo(fn -> if opts[:land], do: steward_land(opts), else: steward(opts) end)

      ["review"] when train ->
        with_repo(fn -> review_train(opts, profile) end)

      ["review"] ->
        with_repo(fn -> review(opts, profile) end)

      ["claim"] when is_binary(branch) ->
        claim(queued!(branch), branch, opts[:auto] == true)

      ["claim" | [_ | _] = changes] ->
        claim(changes, opts[:branch], opts[:auto] == true)

      ["release"] when is_binary(holder) ->
        release_holder(holder)

      ["release" | [_ | _] = changes] ->
        release(changes, opts[:force] == true, opts[:branch])

      ["record_turn", transcript, name] ->
        record_turn(transcript, name)

      ["rehearse" | names] when names != [] or stale ->
        with_repo(fn -> rehearse(names, opts, profile) end)

      ["strategy", "set"] ->
        with_repo(fn -> strategy_set(opts) end)

      ["strategy", "show"] ->
        with_repo(fn -> strategy_show(opts) end)

      ["directive", "add", key, text] ->
        with_repo(fn ->
          directive(Lagrange.Loop.Directive.add(cwd(), key, text, directive_opts(opts)))
        end)

      ["directive", "add"] ->
        key = opts[:again] || Mix.raise("directive add: give KEY TEXT, or --again KEY")

        with_repo(fn ->
          directive(Lagrange.Loop.Directive.repeat(cwd(), key, surface: surface()))
        end)

      ["directive", "done", key] ->
        with_repo(fn -> ledger_done("directive", key) end)

      ["directive", "list"] ->
        with_repo(fn -> ledger_list(kind: "directive") end)

      ["direction", "send"] ->
        with_repo(fn -> direction(:send, nil, opts) end)

      ["direction", verb, id] when verb in ~w(close refuse revert) ->
        with_repo(fn -> direction(String.to_existing_atom(verb), id, opts) end)

      ["direction", "list"] ->
        with_repo(fn -> direction(:list, nil, opts) end)

      ["fleet"] ->
        fleet(opts)

      ["strategist", "wait"] ->
        with_repo(fn -> strategist_wait(opts) end)

      ["strategist", "record"] ->
        with_repo(fn -> strategist_record(opts) end)

      ["strategist", "coach"] ->
        with_repo(fn -> strategist_coach(opts) end)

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

      ["sessions"] ->
        with_repo(fn -> sessions() end)

      ["sessions", "add", id] ->
        with_repo(fn -> sessions_add(id, opts) end)

      ["raise", dep] ->
        with_repo(fn -> pin_raise(dep, opts) end)

      ["deps_drift"] ->
        with_repo(fn -> deps_drift(opts) end)

      _ ->
        Mix.raise(Lagrange.Loop.Commands.usage())
    end
  end

  # `coding-loop/FR-437`, `coding-loop/FR-438`: an unknown, foreign or
  # mistyped switch, or a `--by` other than `person` or `orchestrator`, ends
  # the command before anything runs. An unknown subcommand gets the usage.
  defp switches!(command, opts, invalid) do
    with %{takes: takes} <-
           Lagrange.Loop.Commands.get(command) || Mix.raise(Lagrange.Loop.Commands.usage()) do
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

      if command != "resume" and match?([_, _ | _], Keyword.get_values(opts, :change)),
        do: Mix.raise("mix lagrange.loop #{command}: #{command} takes one --change; nothing ran")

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
    do:
      "#{command} takes #{Enum.map_join(takes, ", ", &(switch(&1) <> value(Lagrange.Loop.Commands.types()[&1])))}"

  defp switch(key), do: "--" <> String.replace(Atom.to_string(key), "_", "-")

  defp value(:boolean), do: ""
  defp value(:integer), do: " N"
  defp value(:string), do: " TEXT"
  defp value(:keep), do: " TEXT"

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
     [
       pool_size: Map.fetch!(@pool_sizes, role),
       parameters: [application_name: "lagrange-loop:" <> name]
     ] ++ @stall_bounds}
  end

  # `coding-loop/FR-684`: the unit's command reads the head itself, the newest one.
  defp after_landing(opts) do
    root = cwd()
    base = opts[:base] || Gatehouse.Base.ref(root)
    commit = Lagrange.Loop.Git.run!(root, ["rev-parse", base <> "^{commit}"])
    outcome = Lagrange.Loop.AfterLanding.run(root, Lagrange.Loop.Config.load(root), commit)
    Mix.shell().info("after_landing: #{outcome} at #{String.slice(commit, 0, 12)}")
  end

  defp pin_raise(dep, opts) do
    case Lagrange.Loop.PinRaise.run(cwd(), dep, Keyword.take(opts, [:base, :to])) do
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

  # `coding-loop/FR-804`: one line per candidate lane and its outcome; an
  # audit that could not run ends the command.
  defp deps_drift(opts) do
    case Lagrange.Loop.DepsDrift.run(cwd(), Keyword.take(opts, [:base, :remote])) do
      {:ok, outcomes} ->
        for {name, outcome} <- outcomes,
            do: Mix.shell().info("lane/#{name}: #{bump_outcome(outcome)}")

        Mix.shell().info("deps_drift: #{length(outcomes)} candidate(s)")

      {:error, errors} ->
        Mix.raise("deps_drift: " <> Enum.join(errors, "; "))
    end
  end

  defp bump_outcome(:held), do: "held on the server, not opened again"
  defp bump_outcome(:passed), do: "passed, pushed"
  defp bump_outcome({:failed, step, log}), do: "failed at #{step}, log #{log}"

  # coding-loop/FR-1884: the agent CLI sessions the loop records.
  defp sessions do
    case Lagrange.Loop.Sessions.lines() do
      [] -> Mix.shell().info("no sessions recorded")
      lines -> Enum.each(lines, &Mix.shell().info(&1))
    end
  end

  defp sessions_add(id, opts) do
    attrs =
      for {key, name} <- [
            kind: "kind",
            account: "account",
            user: "user",
            cwd: "cwd",
            model: "model",
            log: "log"
          ],
          opts[key],
          into: %{"id" => id},
          do: {name, opts[key]}

    attrs =
      Map.put(attrs, "cwd", attrs["cwd"] || cwd())
      |> Map.put("flags", String.split(opts[:flags] || "", " ", trim: true))

    :ok = Lagrange.Loop.Sessions.add(attrs)
    Mix.shell().info("recorded session #{id}")
  end

  defp reap(opts, profile) do
    run = opts[:loop] || Mix.raise("reap needs --loop RUN")

    for {user, {:error, why}} <- Lagrange.Loop.PoolReap.run(profile, run),
        do: Mix.shell().error("reap #{run}: #{user} refused: #{inspect(why)}")

    with_repo(fn ->
      path = Lagrange.Env.get("PATH", "")
      Mix.shell().info(Lagrange.Loop.Stop.reap(File.cwd!(), run, path))
    end)
  end

  # `coding-loop/FR-011/S4`: what a person paused, no agent lifts.
  defp not_an_agent! do
    if Gatehouse.Actor.parse(Lagrange.Env.get("GATEHOUSE_ACTOR")) == :agent,
      do: Mix.raise("GATEHOUSE_ACTOR is agent: only a person or the orchestrator's chat resumes")
  end

  # A rule's answer is no one's intervention.
  defp intervention(["answer", _], opts),
    do: if(opts[:cause] || opts[:runs], do: "answer")

  defp intervention(["answer", _, _ | _], opts),
    do: if(!String.starts_with?(to_string(opts[:by]), "rule:"), do: "answer")

  defp intervention(["release" | _], opts), do: if(opts[:force], do: "release --force")
  defp intervention(["pause"], _opts), do: "pause"
  defp intervention(["resume"], _opts), do: "resume"

  defp intervention(["run" | [_ | _]], opts),
    do: if(!opts[:loop] and !opts[:dry_run], do: "run")

  defp intervention(_rest, _opts), do: nil

  # The commands that act (`coding-loop/FR-197`). Reads record nothing, and
  # the ledger records its own writes.
  @acts ~w(answer approve decide escalate withdraw priority pause resume claim release plan deploy)

  defp act(["run" | [_ | _] = changes], opts),
    do: if(!opts[:loop] and !opts[:dry_run], do: {"run", Enum.join(changes, " ")})

  defp act(["limits"], opts), do: if(t = opts[:turns], do: {"limits", "--turns #{t}"})

  defp act(["answer", text], opts) do
    cond do
      c = opts[:cause] -> {"answer", "--cause #{c} #{text}"}
      r = opts[:runs] -> {"answer", "--runs #{r} #{text}"}
      true -> nil
    end
  end

  defp act(["decide", answer], opts),
    do: if(opts[:match] && opts[:apply], do: {"decide", "--match #{opts[:match]} #{answer}"})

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
    preload()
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

  # `coding-loop/FR-1896`: an orchestrator's hold on a loop, a change, a
  # stream or the unprioritized starts names what lifts it: words in
  # `--lift`, a condition in `--lifts` or an event in `--until-event`.
  # Staging and steward pauses keep their own resume.
  defp orchestrator_lift!(["pause" | _], opts) do
    blank? = fn value -> is_nil(value) or String.trim(value) == "" end

    if opts[:by] == "orchestrator" and not (opts[:staging] == true or opts[:steward] == true) and
         blank?.(opts[:lift]) and is_nil(opts[:lifts]) and is_nil(opts[:until_event]) do
      Mix.raise(
        "pause --by orchestrator: name what lifts the hold with --lift TEXT " <>
          "(a condition in words) or --until-event EVENT; no hold placed",
        exit_status: 2
      )
    end

    if opts[:lift] && blank?.(opts[:lift]) do
      Mix.raise("pause: --lift TEXT takes a non-blank condition; no hold placed", exit_status: 2)
    end

    :ok
  end

  defp orchestrator_lift!(_rest, _opts), do: :ok

  # The options of a change hold: its reason and its lift, a parsed
  # `--lifts` condition first, else the words of `--lift`.
  defp change_lifts(opts) do
    lifts = opts[:lifts] || (opts[:lift] && String.trim(opts[:lift]))
    Keyword.take(opts, [:reason]) ++ if(lifts, do: [lifts: lifts], else: [])
  end

  # `coding-loop/FR-906`: an event or act that does not parse places no hold.
  defp event!(opts) do
    event = opts[:until_event]
    act = opts[:then]

    if act && is_nil(event),
      do: Mix.raise("pause: --then ACT takes --until-event EVENT", exit_status: 2)

    for {value, parse} <- [{event, &HoldEvents.parse/1}, {act, &HoldEvents.parse_act/1}],
        value != nil,
        {:error, reason} <- [parse.(value)],
        do: Mix.raise("pause: " <> reason, exit_status: 2)

    :ok
  end

  defp held_target(opts) do
    Enum.find_value([lane: "lane:", entry: "entry:", draft: "draft:"], fn {key, prefix} ->
      if name = opts[key], do: prefix <> name
    end)
  end

  defp event_attrs(opts),
    do: [event: opts[:until_event], act: opts[:then]] |> Enum.reject(&is_nil(elem(&1, 1)))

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
            "tokens per wake #{figure(w["tokens_per_wake"])} (#{percent(w["tokens_change"])})  " <>
            plan_columns(w)
        )
      end
    end
  end

  defp plan_columns(w) do
    share = if w["plan_share"], do: "#{w["plan_share"]}%", else: "n/a"
    bang = &if(w["plan_miss"] and &1, do: "!", else: "")

    "plan due #{w["plan_due"]}  on time #{w["plan_on_time"]}  share #{share}#{bang.(w["plan_share"] != nil and w["plan_share"] < 95)}  " <>
      "escalated #{w["plan_escalated"]}#{bang.(w["plan_escalated"] > 0)}"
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

  # `coding-loop/FR-1667`: the nightly pass with --scan, then the top 10.
  defp waste_metrics(opts) do
    now = DateTime.utc_now()

    if opts[:scan] do
      accounts = opts[:accounts] && String.split(opts[:accounts], ",", trim: true)

      pass =
        Lagrange.Loop.Waste.run(cwd(), opts[:scan],
          accounts: accounts,
          drafts: opts[:drafts],
          now: now
        )

      Mix.shell().info("#{length(pass.recorded)} sessions recorded")
      for name <- pass.drafts, do: Mix.shell().info("draft\t#{name}")
    end

    rows = Lagrange.Loop.Waste.rows(DateTime.add(now, -(opts[:days] || 1) * 86_400))

    if opts[:json],
      do: Mix.shell().info(JSON.encode!(Enum.take(rows, 10))),
      else: Enum.each(Lagrange.Loop.Waste.table(rows), fn line -> Mix.shell().info(line) end)
  end

  # `coding-loop/FR-2107`: the token report of the last N days.
  defp token_metrics(opts) do
    to = DateTime.utc_now()
    from = DateTime.add(to, -(opts[:days] || 1) * 86_400)
    report = Lagrange.Loop.Tokens.report(Lagrange.Loop.Tokens.load(from, to), from, to)

    if opts[:json],
      do: Mix.shell().info(JSON.encode!(report)),
      else:
        for(
          line <- Lagrange.Loop.Tokens.lines(report, gaps: opts[:gaps]),
          do: Mix.shell().info(line)
        )
  end

  # `coding-loop/FR-887`: the autonomy vitals against their targets.
  defp autonomy_metrics(opts) do
    report =
      Lagrange.Loop.Vitals.report(
        Lagrange.Loop.Config.load(cwd())[:vitals],
        opts[:days] || 7,
        DateTime.utc_now()
      )

    if opts[:json] do
      Mix.shell().info(JSON.encode!(report))
    else
      for line <- Lagrange.Loop.Vitals.lines(report), do: Mix.shell().info(line)
    end
  end

  # `coding-loop/FR-1925`: gate hours by day, class and cause, read only.
  defp gate_time_metrics(opts) do
    report = Lagrange.Loop.GateClass.report(cwd(), opts[:days] || 7, DateTime.utc_now())

    if opts[:json] do
      Mix.shell().info(JSON.encode!(report))
    else
      for d <- report["days"] do
        classes = d["hours"] |> Enum.sort() |> Enum.map_join("  ", fn {k, h} -> "#{k} #{h} h" end)
        Mix.shell().info("#{d["day"]}  #{classes}  repeat #{d["repeat_hours"]} h")

        for {cause, h} <- Enum.sort_by(d["causes"], &(-elem(&1, 1))),
            do: Mix.shell().info("  #{cause}  #{h} h")
      end

      Mix.shell().info("repeat #{report["repeat_hours"]} h")

      for t <- report["tests"],
          do:
            Mix.shell().info(
              "#{t["test"]}  changes #{t["changes"]}  runs #{t["runs"]}  timed out #{t["timed_out"]}"
            )
    end
  end

  defp no_edit_metrics(opts) do
    since = DateTime.add(DateTime.utc_now(), -(opts[:days] || 1) * 86_400)
    rows = Lagrange.Loop.Vitals.no_edit_hours(cwd(), since)

    if opts[:json] do
      Mix.shell().info(JSON.encode!(rows))
    else
      for r <- rows,
          do:
            Mix.shell().info(
              "#{r["window"]}  turns #{r["turns"] || "-"}  no edit #{r["no_edit"] || "-"}"
            )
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
          "#{r["day"]}  idle #{r["idle_hours"]}h  idle parked #{r["idle_parked_minutes"]}m  red #{r["red_hours"]}h  failed units #{r["failed_units"]}  parked #{r["parked"]}  interventions #{r["interventions"]}  oom kills #{r["oom_killed"]}  refused #{r["refused"]}  crashed #{r["crashed"]}  failed transient #{r["failed_transient"]} merits #{r["failed_merits"]}  retries converged #{r["retries_converged"]}  untriaged #{r["untriaged"]}" <>
            "  asks #{r["asks"]} (open age median #{figure(r["ask_age_median_hours"])}h, largest #{figure(r["ask_age_max_hours"])}h)  red idle #{r["red_idle_minutes"]}m  untouched #{figure(r["untouched_share"])}  wakes #{r["wakes"]} (tokens per wake median #{figure(r["tokens_per_wake_median"])}, largest #{figure(r["tokens_per_wake_max"])})  " <>
            "checkout lag #{r["checkout_lag_commits"]} commits #{r["checkout_lag_hours"]}h  " <>
            adherence_line(r) <>
            seat_line(r) <>
            turn_share_line(r) <> if(r["unattended"], do: "  unattended", else: "")
        )
      end
    end
  end

  defp turn_share_line(%{"turn_share" => nil}), do: "  turn share n/a (target >= 80 %)"

  defp turn_share_line(%{"turn_share" => percent}),
    do: "  turn share #{percent} % (target >= 80 %)"

  # `coding-loop/FR-562`: the seat's coding share and idle minutes by cause.
  defp seat_line(%{"coding_share" => share} = r) when is_integer(share) do
    idle = Enum.map_join(r["idle_minutes"], "", fn {c, m} -> ", #{c} #{m}m" end)
    "  coding #{share}% (idle#{idle})"
  end

  defp seat_line(_r), do: ""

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
        do: Lagrange.Loop.Rehearsal.stale(root),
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

    tick_opts =
      Keyword.take(opts, [:base]) ++
        [agent_opts: agent_opts, profile: profile, host_load: &Lagrange.Loop.Limits.load/0]

    if opts[:once] do
      decision =
        Watch.tick(
          root,
          tick_opts ++ [start: fn kind, changes, o -> Watch.run(root, kind, changes, o) end]
        )

      Mix.shell().info(Watch.summary(decision))
    else
      interval = opts[:interval] || Lagrange.Loop.Config.load(root)[:interval]

      :ok = Watch.mark_root(root)
      {:ok, _} = Lagrange.Loop.StateReporter.start_link(root: root)
      Watch.Stop.on_sigterm(self())
      {:ok, beside} = Watch.Beside.start_link()
      tick_opts = tick_opts ++ [beside: beside]
      wait = interval * 1000

      try do
        :stop = CodeIdentity.watch(root, wait, &watch_tick(root, tick_opts, wait, &1))
      after
        Watch.Beside.stop(beside, 30_000)
      end

      Mix.shell().info("stopped; the running loops go on in their units")
    end
  end

  defp watch_tick(root, tick_opts, wait, before) do
    if Lagrange.Loop.ProductBuild.ensure(root, Keyword.take(tick_opts, [:base])) == :ok do
      decision = Watch.tick(root, tick_opts)
      Mix.shell().info(Watch.summary(decision, before))
      work = Watch.startable(decision)

      # A held tick or one with a raised step leaves the last stamp standing.
      if decision.complete do
        tick = {decision.times[:tick], decision.hot}
        now = DateTime.utc_now()
        Lagrange.Loop.HealthPass.ticked(root, div(wait, 1000), now, work, tick)
      end

      Map.take(decision, [:waiting])
    else
      before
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

  # `coding-loop/FR-2254`: `priority CHANGE N` or `priority A=N B=M ...`,
  # every value parsed before anything is written.
  defp priority(args, opts) do
    root = cwd()
    pairs = priority_pairs!(args)

    case Lagrange.Loop.Steer.priorities(root, pairs, steer(opts)) do
      {:ok, :applied, subject} ->
        sha = String.slice(Git.run!(root, ["rev-parse", Gatehouse.Base.ref(root)]), 0, 12)

        for {change, value} <- pairs,
            do:
              Mix.shell().info(
                "#{change}: priority #{value} in #{sha}, priority at rev #{subject.rev}"
              )

      {:ok, :already_applied, subject} ->
        for {change, value} <- pairs,
            do:
              Mix.shell().info(
                "#{change}: priority #{value} already applied, priority at rev #{subject.rev}"
              )

      {:error, reason} ->
        Mix.raise(reason)
    end
  end

  defp priority_pairs!([change, value] = args) do
    if String.contains?(change <> value, "="),
      do: named_pairs!(args),
      else: named_pairs!(["#{change}=#{value}"])
  end

  defp priority_pairs!(args), do: named_pairs!(args)

  defp named_pairs!(args) do
    parsed =
      for arg <- args do
        with [change, text] when change != "" <- String.split(arg, "=", parts: 2),
             {:ok, value} <- Lagrange.Loop.Priority.parse(text) do
          {:ok, {change, value}}
        else
          _ -> {:error, arg}
        end
      end

    case for {:error, arg} <- parsed, do: arg do
      [] ->
        for {:ok, pair} <- parsed, do: pair

      bad ->
        Mix.raise(
          "priority takes CHANGE N|none or CHANGE=N|none... with N a non-negative integer; " <>
            "not #{Enum.join(bad, ", ")}"
        )
    end
  end

  # coding-loop/FR-429, coding-loop/FR-2254
  defp file_hold(changes, opts) do
    reason = opts[:reason] || Mix.raise("hold takes --reason TEXT")
    by = String.to_existing_atom(by(opts))

    case Lagrange.Loop.FileHold.hold(cwd(), changes, reason, by: by) do
      {:ok, sha} ->
        for change <- changes,
            do: Mix.shell().info("#{change}: held in #{String.slice(sha, 0, 12)}: #{reason}")

      {:error, reason} ->
        Mix.raise(reason)
    end
  end

  defp file_unhold(changes, opts) do
    by = String.to_existing_atom(by(opts))

    case Lagrange.Loop.FileHold.unhold(cwd(), changes, by: by) do
      {:ok, sha} ->
        for change <- changes,
            do: Mix.shell().info("#{change}: hold lifted in #{String.slice(sha, 0, 12)}")

      {:error, reason} ->
        Mix.raise(reason)
    end
  end

  defp steer(opts), do: Keyword.take(opts, [:rev, :by]) ++ [surface: surface()]

  # `--for` keeps one addressee's items, and `--critical` the critical ones;
  # `--wait SECONDS` first blocks until a new item opens for it, keeping the
  # wait marker (`coding-loop/FR-756`). Each line leads with the id that acts
  # on it (`coding-loop/FR-2063`).
  defp inbox(opts) do
    root = cwd()
    addressee = opts[:for]
    Lagrange.Loop.Invariants.read!(root)

    if seconds = opts[:wait],
      do:
        Lagrange.Loop.Inbox.wait(
          root,
          addressee,
          seconds,
          Lagrange.Env.get("LAGRANGE_SESSION_ID")
        )

    rows = Watch.drafts(root, Gatehouse.OpenSpec.settings(root))
    addressees = Lagrange.Loop.Inbox.addressees(root, addressee)

    case Enum.filter(
           Lagrange.Loop.Inbox.entries(root, rows),
           &((is_nil(addressee) or &1.addressee in addressees) and
               (!opts[:critical] or &1.severity == "critical"))
         ) do
      [] ->
        Mix.shell().info("nothing waits on a decision")

      entries ->
        for e <- entries do
          at = Enum.join(Enum.reject([e.change, e.task], &is_nil/1), " ")

          Mix.shell().info(
            "#{e.id}\t#{e.addressee}\t#{e.kind}\t#{at}\t#{e.reason}\t#{e.evidence}"
          )
        end
    end

    if addressee in [nil, "none"], do: claim_rows(root)
  end

  # `coding-loop/FR-392`: each live claim the watch of `root` does not hold,
  # one informational row.
  defp claim_rows(root) do
    loop = Claims.loop(root)

    for c <- Claims.live(root), c.branch != loop do
      age = if c.time, do: Lagrange.Loop.HoldLift.age(c.time), else: "?"

      Mix.shell().info(
        "#{c.branch}\tnone\tclaim\t#{c.change}\tclaimed by #{c.branch} on #{c.host} for #{age}\t" <>
          "mix lagrange.loop release --branch #{c.branch} #{c.change}"
      )
    end
  end

  defp follow(change, opts) do
    code = Lagrange.Loop.Follow.follow(cwd(), change, timeout: opts[:timeout])
    if code != 0, do: exit({:shutdown, code})
  end

  defp inbox_wait(seconds, opts) do
    Lagrange.Loop.Invariants.read!(cwd())

    items =
      Lagrange.Loop.Inbox.wait_from(cwd(), opts[:for] || "orchestrator", seconds,
        client: opts[:client] || Path.basename(System.user_home!()),
        from_start: opts[:from_start] == true,
        critical: opts[:critical] == true
      )

    case items do
      [] ->
        Mix.shell().info("no new item in #{seconds} s")

      items ->
        for i <- items do
          at = Enum.join(Enum.reject([i.change, i.task], &is_nil/1), " ")
          Mix.shell().info("#{i.addressee}\t#{i.kind}\t#{at}\t#{i.reason}\t#{i.evidence}")
        end
    end
  end

  defp health(opts, profile) do
    pass =
      Lagrange.Loop.HealthPass.run(cwd(),
        sessions: [accounts: Lagrange.Loop.Accounts.pool(profile)],
        log: opts[:log],
        units: opts[:units],
        disk: paths(opts[:disk]),
        limits:
          [
            disk_free_percent: opts[:disk_floor],
            seat_max_gb: opts[:seat_max_gb],
            seat_garbage_mb: opts[:seat_garbage_mb]
          ]
          |> Enum.reject(&is_nil(elem(&1, 1))),
        canary: canary(opts[:canary]),
        slo: opts[:slo],
        agent_share: if(opts[:agent_share], do: []),
        heartbeat: heartbeat(opts[:heartbeat]),
        delivery: cwd(),
        stamps: [
          file: opts[:gate_stamp],
          hosts: String.split(opts[:check_hosts] || "", ",", trim: true),
          key: opts[:check_key]
        ],
        main: cwd(),
        mirrors: paths(opts[:mirrors]),
        reviews: opts[:reviews] || Path.join(profile.root, "reviews")
      )

    for f <- pass.findings, do: Mix.shell().info("alert\t#{f.key}\t#{f.cause}\t#{f.evidence}")
    for key <- pass.resolved, do: Mix.shell().info("resolved\t#{key}")

    Mix.shell().info(
      "#{length(pass.findings)} findings, #{length(pass.opened)} new, #{length(pass.resolved)} resolved"
    )
  end

  defp drill(fault, opts) do
    dir = opts[:copy] || Mix.raise("drill: give --copy DIR, the loop copy")

    case Lagrange.Loop.Drill.run(fault, Path.expand(dir)) do
      {:ok, result} ->
        Mix.shell().info(result.line)
        if result.verdict != :green, do: exit({:shutdown, 1})

      {:error, why} ->
        Mix.shell().error("drill #{fault}: #{why}")
        exit({:shutdown, 1})
    end
  end

  defp vitals_acted(key, opts) do
    list = fn name ->
      (opts[name] || "") |> String.split(",", trim: true) |> Enum.map(&String.trim/1)
    end

    case Lagrange.Loop.Vitals.acted(cwd(), key, list.(:started), list.(:drafted),
           surface: surface()
         ) do
      {:ok, entry} -> Mix.shell().info(Lagrange.Loop.Orchestrator.line(entry))
      {:error, reason} -> Mix.raise("vitals acted: " <> reason)
    end
  end

  defp vitals(opts) do
    unless opts[:week], do: Mix.raise("vitals: give --week")

    for line <- Lagrange.Loop.Drill.lines(Lagrange.Loop.Drill.vitals()),
        do: Mix.shell().info(line)
  end

  defp heartbeat(nil), do: nil

  defp heartbeat(text) do
    case String.split(text, ":", parts: 2) do
      [path, host] when host != "" -> {path, host}
      _ -> Mix.raise("--heartbeat takes PATH:HOST")
    end
  end

  defp canary(nil), do: nil

  defp canary(text) do
    case paths(text) do
      [checkout, mirror] -> {checkout, mirror}
      _ -> Mix.raise("--canary takes CHECKOUT:MIRROR")
    end
  end

  defp paths(nil), do: []
  defp paths(text), do: String.split(text, ":", trim: true)

  # deployment/FR-1622: the worktrees a live run holds are read from the
  # loop's database when it answers, else none is held.
  defp sweep(opts) do
    held =
      try do
        with_repo(fn -> Lagrange.Loop.WorktreeSweep.held() end)
      rescue
        _ -> []
      catch
        _, _ -> []
      end

    result =
      Lagrange.Loop.WorktreeSweep.run(paths(opts[:roots]),
        quiet_hours: opts[:quiet_hours],
        dry_run: opts[:dry_run],
        held: held
      )

    verb = if opts[:dry_run], do: "would drop", else: "dropped"
    for dir <- result.swept, do: Mix.shell().info("#{verb} _build and deps of #{dir}")
    for {dir, why} <- result.kept, do: Mix.shell().info("kept #{dir}: #{why}")
    Mix.shell().info("#{length(result.swept)} swept, #{length(result.kept)} kept")
  end

  defp pause(opts) do
    Ash.create!(
      Lagrange.Loop.Store.Hold,
      Map.merge(
        %{repo_root: cwd(), target: "all", reason: opts[:reason] || "paused", by: by(opts)},
        event_hold(opts)
      ),
      action: :place
    )

    Mix.shell().info("every start is held until #{until(opts, "mix lagrange.loop resume")}")
  end

  defp pause_target(target, opts) do
    Ash.create!(
      Lagrange.Loop.Store.Hold,
      Map.merge(
        %{repo_root: cwd(), target: target, reason: opts[:reason] || "paused", by: by(opts)},
        event_hold(opts)
      ),
      action: :place
    )

    [kind, name] = String.split(target, ":", parts: 2)

    Mix.shell().info(
      "#{target}: held until #{until(opts, "mix lagrange.loop resume --#{kind} #{name}")}"
    )
  end

  defp resume_target(target, opts) do
    holds =
      Lagrange.Loop.Store.Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(target == ^target and repo_root == ^cwd())
      |> Ash.read!()

    Enum.each(holds, &Ash.update!(&1, %{lifted_by: by(opts)}, action: :lift))
    lifted(target, length(holds), opts)
    Mix.shell().info("lifted #{length(holds)} hold(s) of #{target}")
  end

  # `coding-loop/FR-2065`: a resume's `--reason` is kept on the lift.
  defp lifted(target, n, opts),
    do: Lagrange.Loop.HoldLift.record(cwd(), target, by(opts), opts[:reason], n)

  defp event_hold(opts) do
    case {opts[:until_event], opts[:lift]} do
      {nil, lift} when is_binary(lift) -> %{lifts: String.trim(lift)}
      {nil, _} -> %{}
      {event, _} -> Map.new([lifts: event] ++ event_attrs(opts))
    end
  end

  defp until(opts, resume) do
    case {opts[:until_event], opts[:lift]} do
      {nil, lift} when is_binary(lift) -> String.trim(lift)
      {nil, _} -> resume
      {event, _} -> event <> if(act = opts[:then], do: ", then #{act}", else: "")
    end
  end

  defp resume(opts) do
    holds =
      Lagrange.Loop.Store.Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(target == "all" and repo_root == ^cwd())
      |> Ash.read!()

    Enum.each(holds, &Ash.update!(&1, %{lifted_by: by(opts)}, action: :lift))
    lifted("all", length(holds), opts)
    Mix.shell().info("lifted #{length(holds)} hold(s)")
  end

  # `coding-loop/FR-046`: the hold `staging` stops staging deploys and nothing else.
  defp pause_staging(root, opts) do
    Lagrange.Loop.Staging.pause(root, by(opts), opts[:reason] || "paused")

    Mix.shell().info(
      "staging deploys#{of(opts)} are held until mix lagrange.loop resume --staging#{flag(opts)}"
    )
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

  defp resume_staging(root, opts) do
    {:ok, n} = Lagrange.Loop.Staging.resume(root, by(opts))
    lifted("staging", n, opts)
    Mix.shell().info("lifted #{n} staging hold(s)#{of(opts)}")
  end

  # `coding-loop/FR-367`: the hold `steward` stops the steward before its next action.
  defp pause_steward(opts) do
    Lagrange.Loop.Steward.Pause.pause(steward_of(opts), by(opts), opts[:reason] || "paused")

    Mix.shell().info(
      "the steward#{of(opts)} is held until mix lagrange.loop resume --steward#{flag(opts)}"
    )
  end

  defp resume_steward(opts) do
    {:ok, n} = Lagrange.Loop.Steward.Pause.resume(steward_of(opts), by(opts))
    lifted("steward", n, opts)
    Mix.shell().info("lifted #{n} steward hold(s)#{of(opts)}")
  end

  # `coding-loop/FR-622`: the repository `--repo` names, in words, as a flag and
  # as the steward's hold takes it.
  defp of(opts), do: if(opts[:repo], do: " of #{opts[:repo]}", else: "")
  defp flag(opts), do: if(opts[:repo], do: " --repo #{opts[:repo]}", else: "")
  defp steward_of(opts), do: if(opts[:repo], do: {:repo, opts[:repo]}, else: cwd())

  # The root a `--repo` form acts on, before anything is recorded: for
  # `--staging` the steward's checkout of NAME in the profile's `checkouts:`.
  defp named!(opts, profile) do
    cond do
      opts[:steward] -> cwd()
      opts[:staging] -> checkout!(opts[:repo], (profile.steward || [])[:checkouts], profile)
      true -> Mix.raise("--repo goes with --steward or --staging")
    end
  end

  defp checkout!(_repo, nil, profile),
    do:
      Mix.raise(
        "the host profile #{profile.path} names no steward: [checkouts: DIR], the directory " <>
          "of the steward's checkouts"
      )

  defp checkout!(repo, dir, _profile) do
    case Lagrange.Loop.Steward.Repository.checkout(Path.join(dir, repo), repo) do
      {:ok, root} -> root
      {:error, why} -> Mix.raise("the steward has no checkout of #{repo}: #{why}")
    end
  end

  # `coding-loop/FR-517`: 0 free to start, 1 held (systemd skips the unit),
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

  defp steward_land(opts) do
    if opts[:dry_run], do: Mix.raise("steward --land takes no --dry-run")
    repo = opts[:repo] || Lagrange.Loop.Steward.Repository.name(cwd())
    checkouts = if dir = opts[:checkouts], do: Path.expand(dir)

    case Lagrange.Loop.Steward.land(repo,
           root: cwd(),
           policy: opts[:policy],
           checkouts: checkouts
         ) do
      {:ok, lanes} ->
        for {lane, line} <- lanes, do: Mix.shell().info("#{repo}: #{lane}: #{line}")

      {:error, why} ->
        Mix.shell().info("#{repo}: nothing lands: #{why}")
    end
  end

  defp steward(opts) do
    shadow = opts[:dry_run] == true
    checkouts = if dir = opts[:checkouts], do: Path.expand(dir)

    run =
      Lagrange.Loop.Steward.run(
        root: cwd(),
        policy: opts[:policy],
        log: opts[:log],
        shadow: shadow,
        checkouts: checkouts,
        units: opts[:units],
        land: opts[:land]
      )

    # coding-loop/FR-1615: an audit it cannot write fails the unit before any decision.
    with [text | _] <-
           for({_repo, results} <- run, {"audit", {:error, text}} <- results, do: text) do
      Mix.shell().error(text)
      exit({:shutdown, 1})
    end

    if shadow,
      do: shadow_lines(run),
      else: run |> Lagrange.Loop.Steward.lines() |> Enum.each(&Mix.shell().info(&1))

    for {repo, _results} <- run,
        held = Lagrange.Loop.Steward.Digest.entries_of(repo, DateTime.utc_now()),
        held != [],
        do:
          Mix.shell().info(
            "today's steward digest of #{repo} lists #{length(held)} escalation(s)"
          )
  end

  # `coding-loop/FR-12247`
  defp review_train(opts, profile) do
    runner = Keyword.get(Process.get(@context, []), :runner) || []
    root = cwd()
    config = HostProfile.on_host(profile, Lagrange.Loop.Config.load(root))

    result =
      Lagrange.Loop.TrainReview.run(root,
        base: opts[:base] || "main",
        dir: opts[:dir] || Path.join(profile.root, "reviews"),
        config: config,
        pool: Lagrange.Loop.Accounts.pool(profile, config),
        machine: {HostProfile.turns_dir(profile), config[:lanes]},
        seats: HostProfile.seats_dir(profile),
        agent: runner[:agent] || Lagrange.Loop.Agent.Cli,
        agent_opts: runner[:agent_opts] || []
      )

    case result do
      {:reviewed, data} ->
        Mix.shell().info("#{data["verdict"]}\t#{data["from"]}..#{data["to"]}")
        for f <- data["findings"], do: Mix.shell().info("#{f["became"]}\t#{f["text"]}")
        for path <- data["unread"], do: Mix.shell().info("unread\t#{path}")

      {:failed, reason} ->
        Mix.shell().error("no verdict: #{reason}")
        exit({:shutdown, 1})

      other ->
        Mix.shell().info(to_string(other))
    end
  end

  defp review(opts, profile) do
    kind =
      case {opts[:daily], opts[:weekly]} do
        {true, nil} -> :daily
        {nil, true} -> :weekly
        _ -> Mix.raise("review takes one of --daily, --weekly and --train")
      end

    runner = Keyword.get(Process.get(@context, []), :runner) || []
    root = cwd()
    config = HostProfile.on_host(profile, Lagrange.Loop.Config.load(root))

    r =
      Lagrange.Loop.Review.run(kind,
        root: root,
        dir: opts[:dir] || Path.join(profile.root, "reviews"),
        config: config,
        pool: Lagrange.Loop.Accounts.pool(profile, config),
        agent: runner[:agent] || Lagrange.Loop.Agent.Cli,
        agent_opts: runner[:agent_opts] || [],
        seats:
          if(globs = opts[:seats], do: Enum.flat_map(String.split(globs, ":"), &Path.wildcard/1))
      )

    Mix.shell().info("report\t#{r.report || "not written"}")
    Mix.shell().info("branch\t#{r.branch}")
    for d <- r.drafts, do: Mix.shell().info("draft\t#{d}")
    for d <- r.extended, do: Mix.shell().info("extended\t#{d}")
    for {path, why} <- r.refused, do: Mix.shell().info("refused\t#{path}\t#{why}")

    if is_nil(r.report) do
      Mix.shell().error("review --#{kind} wrote no report: #{r.why}")
      exit({:shutdown, 1})
    end
  end

  # coding-loop/FR-497, design D6: each record, the counts, and whether the log took them.
  defp shadow_lines(run) do
    records = for {_repo, results} <- run, {_key, {:shadow, record}} <- results, do: record
    Enum.each(records, &Mix.shell().info(Lagrange.Loop.Steward.Shadow.line(&1)))
    Mix.shell().info(Lagrange.Loop.Steward.Shadow.summary(records))

    case for(%{log: {:error, reason}} <- records, do: reason) do
      [] -> :ok
      [reason | _] -> Mix.shell().error("the decision log took no shadow row: #{reason}")
    end
  end

  defp pause_unprioritized(opts) do
    Lagrange.Loop.PriorityHold.pause(cwd(), by(opts), opts[:reason] || "paused", event_hold(opts))

    Mix.shell().info(
      "only changes with a priority start until #{until(opts, "mix lagrange.loop resume --unprioritized")}"
    )
  end

  defp resume_stream(opts) do
    {:ok, n} = Lagrange.Loop.StreamCost.resume(cwd(), opts[:stream], by(opts))
    lifted("stream:#{opts[:stream]}", n, opts)
    Mix.shell().info("lifted #{n} hold(s) of stream #{opts[:stream]}")
  end

  defp resume_change(opts) do
    case Keyword.get_values(opts, :change) do
      [change] -> Enum.each(resumed(change, opts), &say/1)
      changes -> for c <- changes, do: c |> resumed(opts) |> Enum.join("; ") |> say()
    end
  end

  defp resumed(change, opts) do
    {:ok, n} = Lagrange.Loop.Spend.resume(cwd(), change, by(opts))
    lifted("change:#{change}", n, opts)
    {_, line} = Lagrange.Loop.Handback.hand_back(cwd(), change, by(opts))

    ["lifted #{n} hold(s) of change #{change}"] ++
      List.wrap(Lagrange.Loop.FileHold.stays(cwd(), change)) ++ [line]
  end

  defp resume_unprioritized(opts) do
    {:ok, n} = Lagrange.Loop.PriorityHold.resume(cwd(), by(opts))
    lifted("unprioritized", n, opts)
    Mix.shell().info("lifted #{n} unprioritized hold(s)")
  end

  # `coding-loop/FR-436`: one change held, the loops that run it stopped,
  # every other change left running.
  defp pause_change(opts) do
    change = opts[:change]

    case Lagrange.Loop.Stop.pause_change(
           cwd(),
           change,
           [by: by(opts)] ++ change_lifts(opts) ++ event_attrs(opts)
         ) do
      {:ok, stopped} ->
        loops =
          if stopped == [],
            do: "no loop ran it",
            else:
              "stopped loop(s) #{Enum.join(stopped, ", ")}, their work kept and claims released"

        until =
          if l = opts[:lifts] || (opts[:lift] && String.trim(opts[:lift])),
            do: l,
            else: until(opts, "mix lagrange.loop resume --change #{change}")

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

  defp plan_add(id, opts) do
    given =
      Keyword.take(opts, [:due, :starts, :lane, :bridge, :retired_by, :base]) ++
        [require_retired_by: true] ++ steer(opts)

    case Lagrange.Loop.PlanItems.add(cwd(), id, given) do
      {:ok, entry} -> Mix.shell().info(Lagrange.Loop.Orchestrator.line(entry))
      {:error, reason} -> Mix.raise(if is_binary(reason), do: reason, else: inspect(reason))
    end
  end

  defp plan_done(id) do
    case Lagrange.Loop.Orchestrator.done(cwd(), "plan", id, surface: surface()) do
      {:ok, entry} -> Mix.shell().info(Lagrange.Loop.Orchestrator.line(entry))
      {:error, reason} -> Mix.raise("plan done: " <> reason)
    end
  end

  defp plan_list(opts) do
    items =
      cwd() |> Lagrange.Loop.PlanItems.items() |> Enum.filter(&(opts[:all] || &1.state != "done"))

    if items == [],
      do: Mix.shell().info("no open plan item"),
      else: Enum.each(items, &Mix.shell().info(Lagrange.Loop.PlanItems.line(&1)))

    # `coding-loop/FR-1898`: a bridge that outlived its retiring change.
    for line <- Lagrange.Loop.PlanItems.bridge_warnings(cwd(), items, opts[:base]),
        do: Mix.shell().info(line)
  end

  defp strategy_set(opts) do
    operator = opts[:operator] || Lagrange.Loop.Orchestrator.person()
    file = opts[:file] || Mix.raise("strategy set: --file PATH names the revision")

    with {:ok, rev} <- Lagrange.Loop.Strategy.read(file),
         {:ok, entry} <-
           Lagrange.Loop.Strategy.set(cwd(), operator, rev, tool: opts[:tool], surface: surface()) do
      Mix.shell().info(Lagrange.Loop.Orchestrator.line(entry))
    else
      {:error, reason} -> Mix.raise("strategy set: " <> reason)
    end
  end

  defp strategy_show(opts) do
    newest = Lagrange.Loop.Strategy.newest(cwd())
    newest = if op = opts[:operator], do: Map.take(newest, [op]), else: newest

    case Lagrange.Loop.Strategy.lines(newest) do
      [] -> Mix.shell().info("no strategy revision")
      lines -> Enum.each(lines, fn line -> Mix.shell().info(line) end)
    end
  end

  defp direction(:send, _id, opts) do
    if (opts[:to] || "orchestrator") != "orchestrator",
      do: Mix.raise("direction send: --to names the orchestrator")

    attrs =
      opts
      |> Keyword.take([
        :decision,
        :reason,
        :done,
        :evidence,
        :metric,
        :predict,
        :act,
        :tool,
        :source
      ])
      |> Map.new()
      |> Map.put(:operator, opts[:operator] || Lagrange.Loop.Orchestrator.person())

    direction_said(
      Lagrange.Loop.Direction.open(cwd(), attrs, policy: opts[:policy]),
      &Lagrange.Loop.Direction.line/1
    )
  end

  defp direction(:close, id, opts),
    do:
      direction_said(
        Lagrange.Loop.Direction.close(cwd(), id, opts[:evidence], opts[:read]),
        &"#{&1.data["key"]} closed"
      )

  defp direction(:refuse, id, opts),
    do:
      direction_said(
        Lagrange.Loop.Direction.refuse(cwd(), id, opts[:reason]),
        &"#{&1.data["key"]} refused: #{&1.data["reason"]}"
      )

  defp direction(:revert, id, opts) do
    operator = opts[:operator] || Lagrange.Loop.Orchestrator.person()

    direction_said(
      Lagrange.Loop.Direction.revert(cwd(), id, operator),
      &"#{&1.data["key"]} reverted by #{operator}"
    )
  end

  defp direction(:list, _id, opts) do
    case Lagrange.Loop.Direction.list(cwd(), open: opts[:open], operator: opts[:operator]) do
      [] ->
        Mix.shell().info("no direction")

      items ->
        Enum.each(items, fn item -> Mix.shell().info(Lagrange.Loop.Direction.line(item)) end)
    end
  end

  defp fleet(opts) do
    if opts[:here] do
      row = Lagrange.Loop.Fleet.here(cwd())
      Mix.shell().info(if opts[:json], do: JSON.encode!(row), else: Lagrange.Loop.Fleet.line(row))
    else
      runner = Keyword.get(Process.get(@context, []), :fleet_runner)

      case {Lagrange.Loop.Fleet.rows(cwd(), operator: opts[:operator], runner: runner),
            opts[:json]} do
        {{:ok, rows}, true} ->
          Mix.shell().info(JSON.encode!(rows))

        {{:ok, rows}, _} ->
          Enum.each(rows, &Mix.shell().info(Lagrange.Loop.Fleet.line(&1)))

        {{:error, reason}, _} ->
          Mix.raise("fleet: " <> reason)
      end
    end
  end

  defp strategist_wait(opts) do
    operator = opts[:operator] || Lagrange.Loop.Orchestrator.person()
    context = Process.get(@context, [])

    wait_opts = [
      seconds: opts[:seconds],
      runner: Keyword.get(context, :fleet_runner),
      sleep: Keyword.get(context, :strategist_sleep),
      clock: Keyword.get(context, :strategist_clock)
    ]

    case Lagrange.Loop.Strategist.wait(cwd(), operator, wait_opts) do
      {:ok, [], elapsed} ->
        Mix.shell().info("no trigger in #{elapsed} s")

      {:ok, found, elapsed} ->
        Enum.each(found, &Mix.shell().info(Lagrange.Loop.Strategist.line(&1, elapsed)))

      {:error, reason} ->
        Mix.raise("strategist wait: " <> reason)
    end
  end

  defp strategist_coach(opts) do
    operator = opts[:operator] || Lagrange.Loop.Orchestrator.person()
    context = Process.get(@context, [])

    coach_opts = [
      runner: Keyword.get(context, :fleet_runner),
      sender: Keyword.get(context, :strategist_sender)
    ]

    case Lagrange.Loop.Strategist.coach(cwd(), operator, coach_opts) do
      {:ok, []} ->
        Mix.shell().info("no shared cause or repeated mistake to coach")

      {:ok, sent} ->
        for s <- sent do
          owned = if s["owner"], do: " owned by #{s["owner"]}", else: ""
          Mix.shell().info("coached #{s["product"]}: #{s["cause"]}#{owned}")
        end

      {:error, reason} ->
        Mix.raise("strategist coach: " <> reason)
    end
  end

  defp strategist_record(opts) do
    operator = opts[:operator] || Lagrange.Loop.Orchestrator.person()

    refs =
      &(&1
        |> to_string()
        |> String.split(",", trim: true)
        |> Enum.map(fn r -> String.trim(r) end))

    case Lagrange.Loop.Strategist.record(
           cwd(),
           operator,
           opts[:trigger],
           refs.(opts[:read]),
           refs.(opts[:did])
         ) do
      {:ok, entry} -> Mix.shell().info(Lagrange.Loop.Orchestrator.line(entry))
      {:error, reason} -> Mix.raise("strategist record: " <> reason)
    end
  end

  defp direction_said({:ok, value}, said), do: Mix.shell().info(said.(value))

  defp direction_said({:refused, item}, _said),
    do:
      Mix.shell().info(
        "#{item.key} refused: no grant; direction_ungranted:#{item.data["id"]} goes to the person"
      )

  defp direction_said({:error, reason}, _said), do: Mix.raise("direction: " <> reason)

  defp directive_opts(opts),
    do: [owner: opts[:owner], done: opts[:done], surface: surface()]

  defp directive({:added, entry}), do: Mix.shell().info(Lagrange.Loop.Orchestrator.line(entry))
  defp directive({:repeated, _entry, reason}), do: Mix.shell().info(reason)
  defp directive({:error, reason}), do: Mix.raise("directive: " <> reason)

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

    json = %{
      body: brief.body,
      state_hash: brief.hash,
      presence: brief.presence,
      attended: brief.attended == "attended: true"
    }

    cond do
      opts[:json] && opening ->
        Mix.shell().info(JSON.encode!(Map.put(json, :opening, opening)))

      opts[:json] ->
        Mix.shell().info(JSON.encode!(json))

      opening ->
        Mix.shell().info(brief.text <> brief.attended <> "\nopening: " <> JSON.encode!(opening))

      true ->
        Mix.shell().info(brief.text <> brief.attended)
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

  defp queued!(name) do
    case Lagrange.Loop.LaneQueue.changes(cwd(), name) do
      {:ok, [_ | _] = changes} -> changes
      {:ok, []} -> Mix.raise("claim: the host's lane queue names no change for #{name}")
      {:error, reason} -> Mix.raise("claim: " <> reason)
    end
  end

  defp claim(changes, name, true) do
    root = cwd()
    branch = name!(root, name) || branch!(root)
    distinct!("claim", changes)

    for change <- changes do
      case Lagrange.Loop.ClaimAuto.run(root, change, branch) do
        :taken -> Mix.shell().info("#{change} is claimed by #{branch}")
        :refreshed -> Mix.shell().info("#{change} claim refreshed for #{branch}")
        :conflict -> Mix.shell().info("#{change} is held by another; not taken")
        :error -> Mix.shell().info("no claim taken: remote did not answer")
      end
    end
  end

  # `coding-loop/FR-2255`: one line per change; a refusal found before any
  # ref is pushed refuses them all.
  defp claim(changes, name, false) do
    root = cwd()
    branch = name!(root, name) || branch!(root)
    distinct!("claim", changes)

    {status, results} = Lagrange.Loop.Claims.claim_all(root, changes, branch, named: name != nil)

    lines =
      for {change, result} <- results do
        case result do
          :ok ->
            {:ok, Enum.join(["#{change} is claimed by #{branch}" | held(root, change)], "\n")}

          {:taken, holder} ->
            {:error, "#{change} is claimed by #{holder}"}

          :error ->
            {:error, "no claim taken: remote did not answer"}
        end
      end

    settle!(status, changes, lines, "nothing claimed")
  end

  # `coding-loop/FR-241`: the tasks the loop already runs, for the lane's brief.
  defp held(root, change) do
    case Claims.loop_tasks(root, change) do
      [] -> []
      lines -> ["  the loop runs these; do not do them:" | Enum.map(lines, &("    " <> &1))]
    end
  end

  # A forced release drops whoever holds the claim, so it names no claimant
  # and needs no branch: it works from a detached checkout too.
  defp release(changes, force?, name) do
    root = cwd()
    branch = name!(root, name) || if(force?, do: "release --force", else: branch!(root))
    distinct!("release", changes)

    results =
      Lagrange.Loop.Claims.release_all(root, changes, branch, force?, named: name != nil)

    lines =
      for {change, result} <- results do
        case result do
          :ok ->
            {:ok, "#{change} is not claimed"}

          {:dropped, holder} ->
            {:ok, "dropped the claim on #{change} held by #{holder}"}

          {:taken, holder} ->
            {:error, "#{change} is claimed by #{holder}, not #{branch}"}

          {:frozen, holder} ->
            {:error, "#{change} is held by the freeze #{holder}; #{frozen(holder)}"}

          :error ->
            {:error, "#{change}: no claim dropped: remote did not answer"}
        end
      end

    settle!(:ok, changes, lines, "")
  end

  defp frozen(holder),
    do: "only mix lagrange.loop release --holder #{hd(String.split(holder, " on "))} drops it"

  # `coding-loop/FR-345`: every claim of one holder, on any host.
  defp release_holder(name) do
    case Lagrange.Loop.Claims.release_holder(cwd(), name) do
      :error ->
        Mix.raise("no claim dropped: remote did not answer")

      {:ok, []} ->
        Mix.shell().info("no claim names #{name}")

      {:ok, results} ->
        settle!(:ok, Enum.map(results, &elem(&1, 0)), Enum.map(results, &held_line(&1, name)), "")
    end
  end

  defp held_line({change, :dropped}, name),
    do: {:ok, "dropped the claim on #{change} held by #{name}"}

  defp held_line({change, :error}, _name),
    do: {:error, "#{change}: no claim dropped: the remote refused"}

  defp distinct!(command, changes) do
    case Enum.uniq(changes -- Enum.uniq(changes)) do
      [] -> :ok
      twice -> Mix.raise("#{command}: #{Enum.join(twice, ", ")} named twice; nothing done")
    end
  end

  # Each change's line; any refusal raises naming every one, and a batch
  # refused before it wrote says that nothing was done.
  defp settle!(status, changes, lines, none) do
    for {:ok, line} <- lines, do: Mix.shell().info(line)

    case for {:error, line} <- lines, do: line do
      [] ->
        :ok

      errors when status == :refused and length(changes) > 1 ->
        Mix.raise(Enum.join(errors ++ [none], "\n"))

      errors ->
        Mix.raise(Enum.join(errors, "\n"))
    end
  end

  defp name!(_root, nil), do: nil

  defp name!(root, name) do
    if error = Lagrange.Loop.Claims.name_error(root, name), do: Mix.raise(error)
    name
  end

  defp branch!(root) do
    case Git.run!(root, ["rev-parse", "--abbrev-ref", "HEAD"]) do
      "HEAD" -> Mix.raise("detached HEAD names no branch to claim for; check out a branch first")
      branch -> branch
    end
  end

  defp push(opts) do
    questions = Keyword.get_values(opts, :question)

    case Lagrange.Loop.Inbox.push(cwd(), nil, questions, opts[:block]) do
      :sent -> Mix.shell().info("push sent: #{length(questions)} questions")
      :skipped -> Mix.shell().info("push skipped: no question and no block")
      {:error, reason} -> Mix.raise("push: on_wait did not take it: #{inspect(reason)}")
    end
  end

  defp digest(opts) do
    digest = Lagrange.Loop.Digest.read(cwd())

    if opts[:json],
      do: Mix.shell().info(JSON.encode!(digest)),
      else: Mix.shell().info(String.trim_trailing(Lagrange.Loop.Digest.format(digest)))
  end

  defp checkin(opts, profile) do
    since =
      if text = opts[:since] do
        case DateTime.from_iso8601(text) do
          {:ok, at, _} -> at
          _ -> Mix.raise("checkin: --since wants an ISO 8601 time, got #{text}")
        end
      end

    pools = if pool = Lagrange.Loop.HostProfile.pool(profile), do: [pool.dir], else: []

    report =
      Lagrange.Loop.Checkin.run(
        since: since,
        pools: pools,
        mirrors: if(opts[:mirrors], do: paths(opts[:mirrors]), else: profile.mirrors),
        lane_reports: profile.lane_reports,
        lane_queue: profile.lane_queue
      )

    if opts[:json],
      do: Mix.shell().info(JSON.encode!(report)),
      else: Mix.shell().info(String.trim_trailing(Lagrange.Loop.Checkin.format(report)))
  end

  # coding-loop/FR-186, FR-190: one provider's lanes and pause by hand.
  defp provider_limits(name, n, opts, profile) do
    p = declared_provider!(profile, name)
    by = opts[:by] || "person"

    case Integer.parse(n) do
      {count, ""} ->
        case Lagrange.Loop.ProviderState.set_lanes(profile.root, p, count, by) do
          :ok -> Mix.shell().info("#{name}: #{count} lanes (set by #{by})")
          {:error, reason} -> Mix.raise(reason)
        end

      _ ->
        Mix.raise("limits #{name} takes a count of lanes, not #{inspect(n)}")
    end
  end

  defp provider_pause(opts, profile) do
    p = declared_provider!(profile, opts[:provider])
    by = opts[:by] || "person"
    Lagrange.Loop.ProviderState.pause(profile.root, p.name, by, opts[:reason])
    Mix.shell().info("#{p.name}: paused by #{by}; its running turns complete")
  end

  defp provider_resume(opts, profile) do
    p = declared_provider!(profile, opts[:provider])
    Lagrange.Loop.ProviderState.resume(profile.root, p.name)
    Mix.shell().info("#{p.name}: resumed")
  end

  defp declared_provider!(profile, name) do
    Enum.find(profile.providers || [], &(&1.name == name)) ||
      Mix.raise("no provider #{name} in the host profile")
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

    window_lines()
  end

  # coding-loop/FR-1876: each account's 5-hour window.
  defp window_lines do
    now = DateTime.utc_now()

    for {account, _use} <- Enum.sort(Lagrange.Loop.LimitHold.uses()) do
      case Lagrange.Loop.LaunchWindow.remaining(account, now) do
        {:ok, %{used: used, resets_at: reset}} ->
          size = Lagrange.Loop.LaunchWindow.window_size(account)
          note = if size, do: "of #{size}", else: "(window size not set: launches are not held)"

          Mix.shell().info(
            "window #{account}: #{used} tokens used #{note}, resets at #{DateTime.to_iso8601(reset)}"
          )

        :unknown ->
          Mix.shell().info("window #{account}: unknown")
      end
    end

    :ok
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

    {done, failed, errors} =
      if opts[:dry_run] do
        {actions, [], []}
      else
        %{done: done, failed: failed, errors: errors} =
          Lagrange.Loop.Gc.apply(root, actions, accounts: accounts)

        {done, failed, errors}
      end

    verb = if opts[:dry_run], do: "would remove", else: "removed"
    removal? = fn a -> elem(a, 0) in [:worktree, :aged, :slot, :branch, :attic] end

    for action <- actions, not removal?.(action) or action in done do
      Mix.shell().info(
        case action do
          {:worktree, path} ->
            "#{verb} worktree #{path}"

          {:aged, path, branch} ->
            "#{verb} worktree #{path} (older than #{ttl} days; changes saved on refs/loop-attic/#{branch}, branch kept)"

          {:slot, path, base, _owner} ->
            "#{if opts[:dry_run], do: "would return", else: "returned"} slot #{path} detached at #{base}"

          {:branch, b} ->
            "#{verb} branch #{b}"

          {:attic, b, n, ref} ->
            "#{if opts[:dry_run], do: "would keep", else: "kept"} #{ref}: branch #{b} holds #{n} commits the base lacks"

          {:kept_branch, b, path} ->
            "kept branch #{b}: checked out at #{path}"

          {:unclean, path} ->
            "unclean: worktree #{path} has uncommitted changes (kept)"

          {:interrupted, id} ->
            if action in done and !opts[:dry_run],
              do: "closed: loop #{id} (its runner is gone and it holds no lease; ended failed)",
              else: "interrupted: loop #{id} (its runner is gone; kept)"

          {:parked, run, id, ask} ->
            "parked: run #{run} of loop #{id} waits on: #{ask} (kept)"
        end
      )
    end

    if actions == [], do: Mix.shell().info("nothing to remove")

    for {wt, files} <- failed, {file, owner} <- files do
      Mix.shell().info("cannot remove #{file} (owner #{owner}); worktree #{wt} kept whole")
    end

    for {{:branch, b}, line} <- errors, do: Mix.shell().info("could not remove #{b}: #{line}")

    if errors != [],
      do: Mix.raise("gc could not remove #{length(errors)} branch(es)")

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

    waited!(fn ->
      case repo.__adapter__().storage_up(repo.config()) do
        {:error, reason} when reason != :already_up ->
          {:error, RuntimeError.exception("could not create the loop's database: " <> reason)}

        _ ->
          {:ok, :up}
      end
    end)

    migrate!()
    Mix.shell().info("the loop's database is ready")
    # This command started past Mix's check of the deps against the lock.
    Lagrange.Loop.NextBuild.fetched(cwd())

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
    preload()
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

  # `coding-loop/FR-1948`: a process that lives through a switch of the runtime keeps its code.
  defp preload do
    :ok = Lagrange.Loop.Runtime.hold(cwd())
    Lagrange.Loop.LiveCode.preload(Mix.Project.build_path(), Gatehouse.Config.read(cwd()))
  end

  defp with_repo(fun, schema \\ :checked) do
    {:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex, :ash])

    # A repo already running has its pool: an MCP server's acts and a test's run on it.
    running = Process.whereis(Lagrange.Loop.Repo) != nil
    connect = db_wait()[:connect] || if(not running, do: &connected/0)
    if connect, do: waited!(connect)
    if schema == :checked, do: schema!()
    fun.()
  end

  defp migrate! do
    repo = Lagrange.Loop.Repo
    path = Application.app_dir(:lagrange_loop, "priv/repo/migrations")

    with_repo(
      fn ->
        waited!(fn -> Lagrange.Loop.DbWait.migration_lock(repo) end)
        Ecto.Migrator.run(repo, path, :up, all: true)
      end,
      :unchecked
    )
  end

  # `coding-loop/FR-2059`: a start applies the pending loop migrations the way setup does.
  defp started?(["run", _ | _], opts), do: !opts[:dry_run]
  defp started?(["watch"], _opts), do: true
  defp started?(["migrate"], _opts), do: true
  defp started?(_rest, _opts), do: false

  defp migrate_pending! do
    if missing = pending() do
      Mix.shell().info(
        "the loop database lacks the migration #{missing}: applying it as setup does"
      )

      try do
        migrate!()
      rescue
        e ->
          Mix.raise(
            "the loop database lacks the migration #{missing} and applying it failed: " <>
              Exception.message(e) <> ": run mix lagrange.loop setup"
          )
      end

      schema!()
    end
  end

  # `coding-loop/FR-512`: one read of the migrations table before a command acts.
  defp schema! do
    if missing = pending(),
      do:
        Mix.raise("the loop database lacks the migration #{missing}: run mix lagrange.loop setup")
  end

  defp pending do
    applied =
      case Ecto.Adapters.SQL.query(Lagrange.Loop.Repo, "SELECT version FROM schema_migrations") do
        {:ok, %{rows: rows}} -> MapSet.new(rows, fn [version] -> version end)
        {:error, %Postgrex.Error{postgres: %{code: :undefined_table}}} -> MapSet.new()
        {:error, error} -> raise error
      end

    migrations()
    |> Path.join("*.exs")
    |> Path.wildcard()
    |> Enum.map(&Path.basename(&1, ".exs"))
    |> Enum.sort()
    |> Enum.find(fn name ->
      {version, _rest} = Integer.parse(name)
      version not in applied
    end)
  end

  # A configure under another build path drops this app from the code path;
  # the loaded task's beam still names where the app lies.
  defp migrations do
    case :code.lib_dir(:lagrange_loop) do
      {:error, :bad_name} -> Path.expand("../..", :code.which(__MODULE__))
      dir -> dir
    end
    |> Path.join("priv/repo/migrations")
  end

  # `coding-loop/FR-734`: one connection is tried first, so a refusal is seen
  # rather than retried out of sight by the pool, and then the pool itself.
  defp connected do
    repo = Lagrange.Loop.Repo

    with {:ok, _} <- if(Process.whereis(repo), do: {:ok, :started}, else: start_repo()),
         do: Lagrange.Loop.DbWait.checkout(repo)
  end

  defp start_repo do
    with {:ok, _} <- Lagrange.Loop.DbWait.connect(Lagrange.Loop.Repo.config()) do
      {:ok, _} = Supervisor.start_link([Process.get(@repo_child)], strategy: :one_for_one)
    end
  end

  defp waited!(attempt) do
    case Lagrange.Loop.DbWait.run(attempt, Keyword.take(db_wait(), [:now, :sleep])) do
      {:ok, value} ->
        value

      {:error, :bound} ->
        Mix.shell().error(
          "no loop database connection after 10 minutes; the loop database is at its limit"
        )

        exit({:shutdown, 75})

      {:error, error} ->
        Mix.raise(Exception.message(error))
    end
  end

  defp db_wait, do: Keyword.get(Process.get(@context, []), :db_wait) || []

  defp forecast(opts) do
    case Lagrange.Loop.ForecastReport.read(cwd()) do
      nil ->
        Mix.shell().info("No forecast computed yet; the reporter computes it each hour.")

      kept ->
        Mix.shell().info(
          if opts[:json], do: JSON.encode!(kept), else: Lagrange.Loop.ForecastReport.text(kept)
        )
    end
  end

  defp status(profile, opts) do
    root = cwd()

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
          status_text(
            Lagrange.Loop.HealthPass.alerts(root) <>
              (HostProfile.slots_drift(profile) || "") <>
              revs(root) <> Lagrange.Loop.Mcp.line(root) <> "\n\n" <> Status.report(root, profile),
            opts[:section]
          )
        )
  end

  # `coding-loop/FR-12244`: the report within the bound, or one section whole.
  defp status_text(text, nil) do
    Lagrange.Loop.Bounded.text(text, "mix lagrange.loop status --json",
      section: &"mix lagrange.loop status --section #{quoted(&1)}"
    )
  end

  defp status_text(text, wanted) do
    sections = Lagrange.Loop.Bounded.sections(text)
    named = &(&1 |> Lagrange.Loop.Bounded.name() |> String.downcase())

    case Enum.filter(sections, fn {title, _} -> named.(title) == named.(wanted) end) do
      [] ->
        Mix.raise(
          "mix lagrange.loop status: no section #{inspect(wanted)}; the sections: " <>
            Enum.map_join(sections, ", ", fn {title, _} -> Lagrange.Loop.Bounded.name(title) end)
        )

      found ->
        Enum.map_join(found, "\n", fn {title, rows} -> Enum.join(["#{title}:" | rows], "\n") end)
    end
  end

  defp quoted(name),
    do:
      if(name =~ ~r/^[\w.-]+$/, do: name, else: "'" <> String.replace(name, "'", "'\\''") <> "'")

  # `coding-loop/FR-207`: the rev a steering command carries.
  defp revs(root) do
    revs = Lagrange.Loop.Steer.revs(root)
    "Rev: " <> Enum.map_join(revs, ", ", fn {subject, rev} -> "#{subject} #{rev}" end) <> "\n\n"
  end

  # `coding-loop/FR-148`: the start checks that need no change, one line each.
  defp doctor(opts, profile) do
    root = cwd()
    runner = Keyword.get(Process.get(@context, []), :runner) || []
    cli = if path = opts[:agent_cli], do: [executable: path], else: []
    config = HostProfile.on_host(profile, Lagrange.Loop.Config.load(root))

    sign_ins =
      Lagrange.Loop.Preflight.sign_ins(
        runner[:agent] || Lagrange.Loop.Agent.Cli,
        Keyword.merge(cli, runner[:agent_opts] || []),
        Lagrange.Loop.Accounts.pool(profile, config)
      )

    checks =
      Lagrange.Loop.Preflight.machine(%{
        root: root,
        base: opts[:base] || Gatehouse.Base.ref(root),
        config: config,
        copy_root: profile.root,
        env: runner[:env] || System.get_env(),
        sign_ins: sign_ins
      })

    for {name, state} <- checks, do: Mix.shell().info("#{name}: #{checked(name, state)}")
    if Enum.any?(checks, &match?({_, {:error, _}}, &1)), do: exit({:shutdown, 1})
  end

  defp checked(_name, :ok), do: "ok"
  defp checked(_name, :unknown), do: "unknown"
  defp checked("sign-in", {:error, reasons}), do: "signed out: " <> Enum.join(reasons, "; ")
  defp checked(_name, {:error, reasons}), do: Enum.join(reasons, "; ")
  defp checked(_name, {:warning, reasons}), do: "warning: " <> Enum.join(reasons, "; ")

  defp loop(changes, opts, profile) do
    preload()

    with_repo(fn ->
      passed = file_holds(changes, opts)
      agent_opts = if cli = opts[:agent_cli], do: [executable: cli], else: []

      cwd()
      |> Runner.run(
        changes,
        Keyword.take(opts, [:base, :from, :model]) ++
          [
            agent_opts: agent_opts,
            profile: profile,
            progress: &say/1,
            passed_holds: passed,
            restart: fn -> restart(changes, opts) end
          ]
      )
      |> report()
    end)
  end

  # coding-loop/FR-427: a person's run passes over a file hold and says so; the
  # orchestrator's is refused. Returns the ids of the holds passed over.
  defp file_holds(changes, opts) do
    holds = Lagrange.Loop.FileHold.active(cwd())
    held = for change <- changes, hold = holds[change], do: {change, hold}

    if held != [] and by(opts) == "orchestrator" do
      Mix.raise(
        Enum.map_join(held, "; ", fn {change, hold} ->
          "#{change} is held by its file: #{hold.reason}"
        end) <>
          "; a person runs it, or a commit removing `hold:` lifts the hold"
      )
    end

    for {change, hold} <- held do
      Mix.shell().info("passing over the file hold on #{change}: #{hold.reason}")
      hold.id
    end
  end

  # `coding-loop/FR-1504`: the run again, in a new BEAM on the dependencies `deps.get` fetched.
  defp restart(changes, opts) do
    {_, code} =
      Lagrange.Loop.Spawn.cmd("mix", run_argv(changes, opts),
        cd: cwd(),
        deadline: 86_400_000,
        inherit: Lagrange.Loop.Spawn.scrubbed(),
        max_output: :infinity,
        into: IO.stream(),
        stderr_to_stdout: true
      )

    exit({:shutdown, code})
  end

  defp run_argv(changes, opts),
    do:
      ["lagrange.loop", "run"] ++
        OptionParser.to_argv(Keyword.take(opts, [:base, :from, :model, :agent_cli])) ++ changes

  # `coding-loop/FR-553`: a run started by hand waits for a slot of the limit,
  # then runs again in a scope unit of the run slice, so the watch counts it.
  defp hand_run(changes, opts, profile) do
    path = context_path()

    if System.get_env(@scoped) || not Lagrange.Loop.Limits.managed?(path) do
      loop(changes, opts, profile)
    else
      if by(opts) == "orchestrator", do: with_repo(fn -> file_holds(changes, opts) end)
      unit = "lagrange-loop-run-" <> Base.encode16(:crypto.strong_rand_bytes(4), case: :lower)
      slot!(unit, opts, profile, path)

      argv =
        ["--user", "--scope", "--quiet", "--collect", "--slice", Lagrange.Loop.Limits.slice()] ++
          ["--unit", unit, "--", find(path, "mix") || "mix" | run_argv(changes, opts)]

      {_, code} =
        Lagrange.Loop.Spawn.cmd(find(path, "systemd-run"), argv,
          cd: cwd(),
          deadline: 86_400_000,
          inherit: Lagrange.Loop.Spawn.scrubbed(),
          max_output: :infinity,
          env: [{@scoped, "1"}],
          into: IO.stream(),
          stderr_to_stdout: true
        )

      if code != 0, do: exit({:shutdown, code})
    end
  end

  defp slot!(unit, opts, profile, path) do
    wait =
      with_repo(fn ->
        Lagrange.Loop.Limits.await_room(cwd(), unit,
          path: path,
          run_memory: profile && profile.run_memory,
          no_wait: opts[:no_wait] == true,
          every: Keyword.get(Process.get(@context, []), :every) || interval_ms(),
          say: &say/1
        )
      end)

    if wait == :full, do: exit({:shutdown, 75})
  end

  defp interval_ms, do: (Lagrange.Loop.Config.load(cwd())[:interval] || 10) * 1000

  defp context_path,
    do: Keyword.get(Process.get(@context, []), :path) || System.get_env("PATH", "")

  defp find(path, name) do
    case :os.find_executable(String.to_charlist(name), String.to_charlist(path)) do
      false -> nil
      found -> List.to_string(found)
    end
  end

  # `coding-loop/FR-662`: the unit runs the loop; this command returns.
  defp run_unit(changes, opts) do
    agent_opts = if cli = opts[:agent_cli], do: [executable: cli], else: []

    cwd()
    |> Watch.run_unit(
      changes,
      Keyword.take(opts, [:base, :from, :model]) ++
        [agent_opts: agent_opts, path: Lagrange.Env.get("PATH", "")]
    )
    |> case do
      {:ok, name} ->
        Mix.shell().info("loop started in #{name}; see systemctl --user status #{name}")

      {:error, reason} ->
        Mix.raise(reason)
    end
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
  # `coding-loop/FR-553`: with no slot it says so, and `--no-wait` records nothing and exits 75.
  defp answer(args, opts, profile) do
    {ids, text} = targets!("answer", args)
    room = room(profile)

    if match?({0, _}, room) and opts[:no_wait] do
      say("queued: " <> elem(room, 1))
      exit({:shutdown, 75})
    end

    tried!(ids, &answer_run(&1, text, opts, room))
  end

  defp room(profile),
    do: Lagrange.Loop.Limits.room(context_path(), run_memory: profile && profile.run_memory)

  # The targets of `args` and the text after them (`coding-loop/FR-12411`).
  # Unquoted words of a text would be read as targets and its last word as
  # the text, so the command ends before it records one.
  defp targets!(command, args) do
    {ids, [text]} = Enum.split(args, -1)

    case match?([_, _ | _], ids) && Lagrange.Loop.Decide.words(cwd(), ids) do
      [_ | _] = words ->
        Mix.raise(
          "#{command}: #{Enum.join(words, ", ")} names no id and no change with a run; " <>
            "quote a text of several words; nothing recorded"
        )

      _ ->
        {ids, text}
    end
  end

  # Tries every target; the refused ones are raised together, each named
  # when there are several (`coding-loop/FR-12411`).
  defp tried!(ids, fun) do
    outcomes = for id <- ids, do: {id, fun.(id)}

    if Enum.any?(outcomes, &(elem(&1, 1) == :answered)) and not Watch.watching?(cwd()),
      do: say("no watch is live: the answer is kept until mix lagrange.loop watch runs")

    case for {id, {:error, reason}} <- outcomes, do: {id, reason} do
      [] -> :ok
      [{_, reason}] when length(ids) == 1 -> Mix.raise(reason)
      refused -> Mix.raise(Enum.map_join(refused, "\n", fn {id, r} -> "#{id}: refused: #{r}" end))
    end
  end

  defp answer_run(id, text, opts, room) do
    root = cwd()

    with {:ok, found} <- Lagrange.Loop.Decide.run_for(root, id) do
      run = String.slice(found.id, 0, 8)

      case Lagrange.Loop.Decide.decide(root, {:run, found.id}, text, actor(opts)) do
        {:ok, :decided, result} ->
          say("run #{run}: #{said(result)}")
          if match?({0, _}, room), do: say("queued: " <> failed(root, found) <> elem(room, 1))
          :answered

        {:ok, :already_applied} ->
          say("run #{run}: already applied")

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  defp failed(root, run) do
    case Lagrange.Loop.Delivery.failure(root, run) do
      nil -> ""
      reason -> "its last delivery failed: #{reason}; "
    end
  end

  # `coding-loop/FR-433`: one answer to every waiting ask of a cause, its
  # members read now.
  defp answer_cause(id, text, opts) do
    root = cwd()

    names =
      for c <- Gatehouse.OpenSpec.Tree.changes(root, Gatehouse.OpenSpec.settings(root)), do: c.id

    case Lagrange.Loop.Decide.decide(root, {:cause, id}, text, actor(opts) ++ [names: names]) do
      {:ok, :decided, outcomes} ->
        for {run, outcome} <- outcomes,
            do: Mix.shell().info("run #{String.slice(run.id, 0, 8)}: #{said(outcome)}")

        done = Enum.count(outcomes, &(elem(&1, 1) == :recorded))
        Mix.shell().info("cause #{id}: #{done} of #{length(outcomes)} runs answered")

      {:error, reason} ->
        Mix.raise(reason)
    end
  end

  # `coding-loop/FR-463`: one answer to each named run, in order; a refused
  # run stops none of the others.
  defp answer_runs(list, text, opts) do
    root = cwd()
    runs = list |> String.split(",") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

    if runs == [],
      do: Mix.raise("answer --runs takes ID,ID,... TEXT; the list is empty and nothing ran")

    taken =
      for run <- runs do
        case Lagrange.Loop.Decide.decide(root, {:run, run}, text, actor(opts)) do
          {:ok, :decided, result} ->
            Mix.shell().info("run #{run}: #{said(result)}")
            :recorded

          {:ok, :already_applied} ->
            Mix.shell().info("run #{run}: already applied")
            :applied

          {:error, reason} ->
            Mix.shell().info("run #{run}: refused: #{reason}")
            :refused
        end
      end

    if :recorded in taken and !Watch.watching?(root),
      do:
        Mix.shell().info(
          "no watch is live: the answers are kept until mix lagrange.loop watch runs"
        )

    if :refused in taken, do: exit({:shutdown, 1})
  end

  defp said(:recorded), do: "answer recorded; the watch resumes it"
  defp said(:restart), do: "restart queued"
  defp said(:gone), do: "no longer waiting"
  defp said(:person), do: "left for the person"
  defp said({:refused, reason}), do: reason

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
  defp decide(args, opts, profile) do
    {ids, answer} = targets!("decide", args)
    targets = Map.new(ids, &{&1, Lagrange.Loop.Decide.target(cwd(), &1)})
    room = if Enum.any?(targets, &match?({_, {:run, _}}, &1)), do: room(profile)

    tried!(ids, fn id ->
      case targets[id] do
        {:run, _} -> answer_run(id, answer, opts, room)
        item -> decide_item(item, answer, opts)
      end
    end)
  end

  defp matching(nil), do: %{}

  defp matching(text) do
    [kind | glob] = String.split(text, ",", parts: 2)
    %{kind: kind, glob: List.first(glob)}
  end

  # `decide --match` (`coding-loop/FR-12432`): a class of items in one call.
  defp decide_match(%{kind: kind, glob: glob}, args, opts) do
    if not match?([answer] when answer != "", args),
      do: Mix.raise("decide --match takes one ANSWER; nothing recorded")

    if !!opts[:dry_run] == !!opts[:apply],
      do: Mix.raise("decide --match takes --dry-run or --apply; nothing recorded")

    done =
      Lagrange.Loop.Decide.match(
        cwd(),
        {kind, glob},
        hd(args),
        [apply: opts[:apply] == true] ++ actor(opts)
      )

    count = length(done.taken)
    say(if(opts[:apply], do: "settled #{count}: #{hd(args)}", else: "would settle #{count}"))

    if opts[:dry_run] do
      for {{kind, to}, n} <-
            done.taken |> Enum.frequencies_by(&{&1.kind, &1.addressee}) |> Enum.sort(),
          do: say("#{kind} for #{to}: #{n}")

      for item <- Enum.take(done.taken, 3),
          do: say("  #{item.key}: #{item.reason |> String.split("\n") |> hd()}")
    end

    if done.person > 0,
      do: say("left #{done.person} #{plural("item", done.person)} of the person")

    if done.asks > 0, do: say("left #{done.asks} #{plural("ask", done.asks)} of waiting runs")
  end

  defp plural(word, 1), do: word
  defp plural(word, _n), do: word <> "s"

  defp decide_item({:item, id} = item, answer, opts) do
    case Lagrange.Loop.Decide.decide(cwd(), item, answer, actor(opts)) do
      {:ok, :decided, _} -> say("item #{id}: decided #{answer}")
      {:ok, :already_applied} -> say("item #{id}: already applied")
      {:ok, :closed, reason} -> say("item #{id}: closed, #{reason}")
      {:error, reason} -> {:error, reason}
    end
  end

  defp escalate(id, opts) do
    root = cwd()

    case Lagrange.Loop.Decide.escalate(
           root,
           Lagrange.Loop.Decide.target(root, id),
           actor(opts) ++ [reason: opts[:reason]]
         ) do
      {:ok, _item} -> Mix.shell().info("#{id}: addressed to the person")
      {:error, reason} -> Mix.raise(reason)
    end
  end

  # `coding-loop/FR-739`: one waiting run, by its id prefix, ends withdrawn.
  defp withdraw(prefix, opts) do
    root = cwd()
    reason = opts[:reason] || "withdrawn by command"

    case Enum.filter(Lagrange.Loop.Inbox.waiting(root), &String.starts_with?(&1.id, prefix)) do
      [run] ->
        run = Lagrange.Loop.Inbox.withdraw_run(root, run, reason)

        Mix.shell().info(
          "run #{String.slice(run.id, 0, 8)} #{run.change} #{run.task}: #{run.ask}"
        )

      [] ->
        Mix.raise("no waiting run matched #{prefix}")

      runs ->
        Mix.raise(
          "#{prefix} matches #{length(runs)} waiting runs: " <>
            Enum.map_join(runs, ", ", &String.slice(&1.id, 0, 8))
        )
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

    case Watch.commit_refusal(root, "the approval commit") do
      :ok ->
        approve(root, root, names, opts)

      {:error, reason} ->
        if Git.run(root, ["config", "--type=bool", "--get", "lagrange.watchRoot"]) !=
             {:ok, "true"},
           do: Mix.raise(reason)

        work_checkout(root, names, reason, &approve(root, &1, names, opts))
    end
  end

  # `coding-loop/FR-10193`: in a watch's root the approval is made in a
  # detached checkout of the base's fetched tip, pushed as `coding-loop/FR-730`
  # pushes, and the checkout is removed; a base with no remote keeps the refusal.
  defp work_checkout(root, names, refusal, fun) do
    remote =
      try do
        push_remote!(root, Git.run!(root, ["rev-parse", "HEAD"]), names)
      rescue
        Mix.Error -> Mix.raise(refusal)
      end

    Git.run!(root, ["fetch", "-q", remote])

    work =
      Gatehouse.TempPath.path("lagrange-approve")

    base = Gatehouse.Base.ref(root)
    tip = if String.starts_with?(base, remote <> "/"), do: base, else: "#{remote}/#{base}"
    Git.run!(root, ["worktree", "add", "-q", "--detach", work, tip])

    try do
      File.cd!(work, fn -> fun.(work) end)
    after
      for dir <- [Path.join(work <> ".loop", "watch"), work],
          do: Git.run(root, ["worktree", "remove", "--force", dir])

      File.rm_rf(work <> ".loop")
    end
  end

  defp approve(root, work, names, opts) do
    head = Git.run!(work, ["rev-parse", "HEAD"])
    remote = if detached?(work), do: push_remote!(work, head, names)
    view = Watch.view(work, head, [])

    drafts =
      for r <- Watch.read(view, Gatehouse.OpenSpec.settings(view)),
          r.state == :awaiting_approval,
          into: %{},
          do: {r.id, r}

    targets =
      for name <- names, r = drafts[name] do
        version =
          case Git.run(work, ["rev-parse", "HEAD:openspec/changes/#{name}/proposal.md"]) do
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

    commit = Git.run!(work, ["rev-parse", "HEAD"])
    if remote && commit != head, do: publish(work, head, commit, remote, names)
  end

  defp detached?(root), do: match?({:error, _}, Git.run(root, ["symbolic-ref", "-q", "HEAD"]))

  # `coding-loop/FR-732`: the remote the base names, directly or through
  # its branch's upstream; none refuses before any decision is recorded.
  defp push_remote!(root, head, names) do
    base = Gatehouse.Base.ref(root)
    remotes = root |> Git.run!(["remote"]) |> String.split("\n", trim: true)

    upstream =
      case Git.run(root, ["config", "branch.#{base}.remote"]) do
        {:ok, remote} when remote not in ["", "."] -> remote
        _ -> nil
      end

    named =
      case String.split(base, "/", parts: 2) do
        [remote, _] -> if remote in remotes, do: remote
        _ -> nil
      end

    named || upstream ||
      Mix.raise(
        "HEAD is detached at #{String.slice(head, 0, 12)} and the base #{base} names no remote, " <>
          "so the approval would sit on a detached HEAD only; nothing was decided or written. " <>
          "Run in a checkout on a branch that can push: mix lagrange.loop approve " <>
          Enum.join(names, " ")
      )
  end

  # `coding-loop/FR-730`: the approval commit goes on `approve/<sha8>`, is
  # pushed without force, and the checkout goes back to `was`, a failed
  # push included.
  defp publish(root, was, commit, remote, names) do
    branch = "approve/" <> String.slice(commit, 0, 8)
    push = ["push", remote, "#{branch}:refs/heads/#{branch}"]
    Git.run!(root, ["branch", branch, commit])
    pushed = Git.run(root, push)
    Git.run!(root, ["checkout", "-q", "--detach", was])

    Mix.shell().info("approved: #{Enum.join(names, " ")} in #{commit}")

    case pushed do
      {:ok, _} ->
        changes = Enum.map_join(names, " ", &"--change #{&1}")
        Mix.shell().info("pushed: #{branch} to #{remote}")

        Mix.shell().info(
          "lands when: mix gatehouse.land enqueue #{branch} #{changes} runs in a landing " <>
            "checkout after `git fetch #{remote}`"
        )

      {:error, {_status, out}} ->
        Mix.raise(
          "push of #{branch} to #{remote} failed: #{String.trim(out)}\n" <>
            "the commit is kept on the local branch #{branch} and the decisions stay recorded; " <>
            "retry: git " <> Enum.join(push, " ")
        )
    end
  end
end
