defmodule Lagrange.Loop.Config do
  # lint.comments:long
  @moduledoc """
  The `loop:` section of `.gatehouse.exs` (`coding-loop/FR-022`,
  `coding-loop/FR-052`), declared under `extensions:`. Keys and defaults are at
  `@defaults`, `@land`, `@staging`, `@health`, `@orchestrator` and `@standing`;
  `nil` turns a limit off.

  - `models:`: `coder:`, `planner:` (default opus, high), `reviewer:`, `fallback:`,
    `standard_reviewer:` (opus, medium; high when critical), `light_reviewer:` (sonnet, medium),
    the reviewer of a change whose tasks all ran at `gate` or `mechanical`, never on the
    `mechanical` entry's model (`coding-loop/FR-2165`), and `mechanical:`, which when set
    stands for the `mechanical` tier (`coding-loop/FR-1952`), each a model name
    or `[model:, effort:, window:, max_output:, max_turns:, max_budget_usd:]`,
    or one per blast radius. `tiers:`: a task tier to an entry, an entry per radius or
    `:runner`, over the defaults `@tiers` (`coding-loop/FR-2157`). `turn_kinds:`: modules that
    implement `Lagrange.Loop.Turn`, added to the platform's kinds (`coding-loop/FR-2179`). `ladder:`: a tier to
    `{AFTER, NEXT}` over `Lagrange.Loop.Turn.Ladder.defaults/0` (`coding-loop/FR-2181`). `brief:`, false to start a thin `deep` task without its brief turn (`coding-loop/FR-2164`). `skills:`: `code:` and `review:` (`coding-loop/FR-144`).
  - `staging:`: `host:` (none deploys nothing), `quiet_minutes:`, `smoke:`
    (`coding-loop/FR-045`), and `deploy:`, the argv run for `mix host.deploy`
    (`coding-loop/FR-309`), or `release:` (`row:`, `dir:`, `build:`, `env:`),
    a build and `lagrange-serve` install (`coding-loop/FR-398`).
  - `health:`: `stall_minutes:`, `red_minutes:`, `unit_retries:`, `tail_lines:`
    (`coding-loop/FR-272` to `coding-loop/FR-274`), `stall_retries:` and
    `stall_cooldown_minutes:`, a stalled change's restarts (`coding-loop/FR-476`),
    `failed_retries:` and `failed_retry_hours:`, a failed change's restarts
    (`coding-loop/FR-665`), `machine_retries:` and `machine_backoff_minutes:`, the
    tries of a machine park and the backoff before the first (`coding-loop/FR-10465`),
    and `idle_use:` and `parked_minutes:`, when a host
    is idle behind asks (`coding-loop/FR-431`); `slot_wait_minutes:`,
    `steward_silent_minutes:` (nil: six times the steward's period) and
    `converge_hours:`, the `slot_wait`, `steward_silent` and `host_behind`
    items (`coding-loop/FR-590` to `coding-loop/FR-592`);
    `harness_pressure:`, the memory pressure in percent that classes a thrash
    red harness (`coding-loop/FR-1590`); `output_minutes:`, the window
    of the no-output item (`coding-loop/FR-578`); and `host_repo:`, the path of the
    host's repository, whose Lagrange pin its gate scripts are held to
    (`coding-loop/FR-2134`).
  - `archive:`, run on the archived tree before its commit (`coding-loop/FR-270`);
    `archive_gate:`, the commands that judge an archive run's archived tree
    (`coding-loop/FR-269`);
    `finish: [merged:]`, run on the finish's rebased head before its landing gate,
    their changes committed (`coding-loop/FR-1543`);
    `prepare:`, mix commands a slot runs after `compile` (`coding-loop/FR-645`);
    `after_landing:`, run once per new base head (`coding-loop/FR-684`);
    `code_paths:`, the loop's own code whose landing the watch follows
    (`coding-loop/FR-966`); `stale_after:`, the seconds a loop's key lives
    unrenewed (`coding-loop/FR-301`).
  - `lanes:`, `plan:` and `budget: [weekly_tokens:, reserve:]` (`coding-loop/FR-140`),
    and `load_per_core:`, shown by `status` beside the host profile's
    (`coding-loop/FR-523`); no turn waits on the load (`coding-loop/FR-1917`).
  - `fleet:`: `file:`, the fleet file, and `checkouts:`, each product's directory on
    its loop host (default `/srv/PRODUCT`), read by `fleet` (`coding-loop/FR-2055`).
  - `orchestrator:`: `brief_bytes:`, `presence_minutes:` (`coding-loop/FR-196`),
    `handoff: [on_compaction:, context_tokens:, landings:]` (`coding-loop/FR-198`),
    `window: [tokens:]` (`coding-loop/FR-753`), `runway_hours:`
    (`coding-loop/FR-755`) and `objectives:` (`coding-loop/FR-757`).
  - `shared_paths:` and `exclusive_paths:` are read by nothing: no path
    lock keeps a run from starting (`coding-loop/FR-403`); a config that
    names them still loads.
  - `worktree_ttl_days:` (`coding-loop/FR-353`), `claim_lapse_hours:`
    (`coding-loop/FR-344`), `slot_wait_minutes:` (`coding-loop/FR-586`),
    `refill_after:` and `alert_after:`, the minutes a seat runs below its target
    before the steward may refill it and before its item opens
    (`coding-loop/FR-563`, `FR-564`), `output_floor:`, the task commits an
    hour under which the steward's stall item opens (`Lagrange.Loop.Steward.Stall`),
    `silent_minutes:`, `read_only:` (`coding-loop/FR-450`), `land: [intake:]`,
    where a raise lane goes (`coding-loop/FR-599`, `platform/FR-317`), and
    `land: [auto:]` (`coding-loop/FR-598`), `land: [handoff:]`, true to queue a finished
    change from its own worktree and end the run (`coding-loop/FR-155`); `task_gate:`, `:async` (the default) to check a coder turn with the guards and gate its task commit off the slot, its verdict brought to the next turn (`coding-loop/FR-2026`, `coding-loop/FR-2069`), `:sync` to run the full gate in the slot, `:end` to check a turn with the guards and the task's Verify tests and gate no task commit, the finish gate judging the head once (`coding-loop/FR-2145`), which a host profile's `task_gate: :end` sets where the default stands (`coding-loop/FR-12494`);
    `heal_diverged:` (`coding-loop/FR-881`);
    `base_changed_answer:`, `false` to leave a parked run whose base changed its
    change waiting (`coding-loop/FR-797`);
    `refused_commit_rule:`, `false` to park every refused commit of a run whose
    base moved instead of merging the base and committing once more
    (`coding-loop/FR-1627`);
    `placement:`, per role the kinds or providers it may run on, in order, and
    `reviewer_apart:`, `false`, `:provider` or `:kind` (`coding-loop/FR-188`);
    `switch_after:`, the seconds of a `:quota` reset within which a batch waits on
    its provider rather than moving (`coding-loop/FR-185`);
    `load_wait:` (`coding-loop/FR-885`) and `silent_after:` (`coding-loop/FR-886`), seconds;
    `public:`, the URL of the public repository whose `main` the watch reads (`deployment/FR-1936`);
    `delivery_begin_minutes:` and `delivery_wall_minutes:`, the minutes from a delivery unit's start
    until its command begins and of the whole delivery, past either of which the watch ends it
    (`coding-loop/FR-1976`); `silent_stop_after:`, the seconds a live run unit with no agent
    process may record nothing under the load hold (nil: four times `limit_wait`, `false`
    off, `coding-loop/FR-1993`); `agent_share: [window_s:, foreign_share:, loops_reserved:]`,
    the health pass's agent share check (`coding-loop/FR-1955`); `askless_after:`, the seconds a run
    may wait with no recorded ask and no hold before the watch withdraws it (`false` off).
  - `forecast: [wip:, window_days:]`, a stream's slots and the days of the delivery rate (`coding-loop/FR-934`).
  - `vitals:`: the autonomy targets (`coding-loop/FR-887`), `tasks_per_day:`, the
    ticked tasks a day the daily review holds the loop to (0 for none, `coding-loop/FR-1906`),
    and `minutes:`, the clock of the watch's `vitals` entry (`coding-loop/FR-2039`).
  - `cost_window:` and `cost_ceiling:` hold a stream that spends without
    converging (`coding-loop/FR-031`); `park_ceiling:` opens a fix item for
    a stream that parks (`coding-loop/FR-1958`).
  - `budget: [weights:]` weighs each token class (`coding-loop/FR-453`).
  - `budget: [prices:]` sets USD per million tokens by model key (`coding-loop/FR-2166`).
    `session_spend:` halts a turn past that many `session_tokens` of weighted
    tokens (`coding-loop/FR-285`), continued up to `repairs:` times
    (`coding-loop/FR-377`); `change_spend:` holds a change past that many since
    its last closed task (`coding-loop/FR-282`); `idle_rounds:` is a coder
    turn's round cap without an edit (`coding-loop/FR-1650`).
  - `batch_rule:`, `batch_affinity:` (`coding-loop/FR-347`), `line_affinity:`
    (`coding-loop/FR-349`), `batch_rotate:` (`coding-loop/FR-254`, `coding-loop/FR-350`),
    `turn_waits:` (`coding-loop/FR-481`), `coder_rules:`, the product's `{name, fix}`
    lines of the coder prompt (`coding-loop/FR-2187`), `bash_output_chars:`, the coder's Bash output cap
    (`coding-loop/FR-2162`), `models: [scout:]`, the coder's read-only subagent model (default haiku,
    `nil` drops it; `coding-loop/FR-2160`), and `config_dir:`, the default account's
    `CLAUDE_CONFIG_DIR`, unset when `nil` (`coding-loop/FR-471`).
  - `standing:`: the decisions the owner leaves to the loop, `overflow:`,
    `base_moved:`, `reserve:` and `split_depth:` (`coding-loop/FR-469`,
    `coding-loop/FR-470`).
  """
  @moduledoc tier: :extension

  @behaviour Gatehouse.Config.Section

  require Logger

  @radii [:contained, :coupled, :critical]
  @roles [
    :coder,
    :planner,
    :reviewer,
    :fallback,
    :mechanical,
    :standard_reviewer,
    :light_reviewer
  ]

  @light_reviewer [model: "sonnet", effort: "medium"]

  @tiers [
    gate: :runner,
    mechanical: [model: "haiku", effort: "medium"],
    standard: [model: "sonnet", effort: "medium"],
    deep: [model: "opus", effort: "high"]
  ]

  @defaults [
    gate: "precommit",
    task_gate: :async,
    finish_gate: "precommit",
    archive_gate: ["openspec validate --strict", "mix gatehouse.openspec.check"],
    repairs: 2,
    forbidden_env: [],
    tools: [],
    lanes: nil,
    gate_waits: nil,
    load_per_core: 2.0,
    plan: nil,
    budget: [],
    tier: :delegated_cli,
    brief: true,
    models: [coder: "opus", fallback: "sonnet"],
    tiers: [],
    skills: [code: "openspec-apply-change", review: "lagrange-reviewer"],
    batch_tasks: nil,
    forecast: [],
    batch_rotate: false,
    batch_rule: :affinity,
    batch_affinity: 0.2,
    session_tokens: 220_000,
    soft_share: 0.55,
    answer_keeps_uncommitted: true,
    pack_bytes: 6000,
    interval: 60,
    plan_approval: :auto,
    turn_waits: :deny,
    coder_rules: [],
    bash_output_chars: 15_000,
    scout_model: "haiku",
    turn_kinds: [],
    ladder: nil,
    task_share: 0.25,
    line_tasks: 12,
    line_affinity: 0.5,
    finish: [],
    migration_paths: ["priv/repo/migrations", "priv/resource_snapshots"],
    followups_max: 10,
    on_wait: nil,
    limit_wait: 1800,
    load_wait: 7200,
    silent_after: 3600,
    session_resumes: 3,
    resume_margin_seconds: 120,
    review_rounds: 2,
    finish_repairs: 1,
    push: nil,
    scr_daily: 3,
    worktree_ttl_days: 3,
    claim_lapse_hours: 6,
    shared_paths: [],
    exclusive_paths: [],
    slot_wait_minutes: 30,
    delivery_begin_minutes: 15,
    delivery_wall_minutes: 180,
    silent_stop_after: nil,
    askless_after: 7200,
    refill_after: 10,
    alert_after: 30,
    output_floor: 3,
    silent_minutes: 30,
    cost_window: 10,
    stale_after: 300,
    cost_ceiling: nil,
    park_ceiling: 0.3,
    change_spend: 62.9,
    session_spend: 15.7,
    idle_rounds: 22,
    staging: [],
    health: [],
    vitals: [],
    orchestrator: [],
    fleet: [],
    archive: [],
    standing: [],
    prepare: [],
    after_landing: [],
    code_paths: [
      "packages/lagrange_loop/**",
      "packages/gatehouse/**",
      "packages/gatehouse_openspec/**",
      "mix.lock"
    ],
    config_dir: nil,
    read_only: [],
    land: [],
    heal_diverged: true,
    agent_share: [],
    base_changed_answer: true,
    refused_commit_rule: true,
    placement: nil,
    reviewer_apart: false,
    switch_after: 900,
    public: nil
  ]

  @staging [host: nil, quiet_minutes: 30, smoke: [], deploy: nil, release: nil]
  @release [build: ["mix", "release", "--overwrite"], env: []]
  @health [
    stall_minutes: 30,
    red_minutes: 120,
    unit_retries: 1,
    tail_lines: 40,
    stall_retries: 2,
    stall_cooldown_minutes: 30,
    failed_retries: 2,
    failed_retry_hours: 6,
    machine_retries: 2,
    machine_backoff_minutes: 15,
    idle_use: 0.5,
    parked_minutes: 30,
    slot_wait_minutes: 30,
    steward_silent_minutes: nil,
    converge_hours: 24,
    host_repo: nil,
    harness_pressure: 30,
    output_minutes: 120
  ]
  @vitals [
    hand_acts_per_day: 2,
    tasks_per_day: 0,
    longest_without_hand_h: 72,
    stalled_run_h_per_day: 24,
    loop_closed_share: 0.9,
    overload_recover_min: 30,
    diverged_recover_min: 30,
    death_recover_min: 15,
    minutes: 60
  ]
  @land [auto: true, intake: nil, handoff: false]
  @orchestrator [
    brief_bytes: 8192,
    presence_minutes: 30,
    delegate_after: 3,
    handoff: [],
    window: [],
    runway_hours: 4,
    objectives: [item_age_minutes: 10, runway_low_minutes: 0]
  ]
  @fleet [file: nil, checkouts: %{}]
  @window [tokens: 200_000]
  @objectives [:item_age_minutes, :runway_low_minutes]
  @handoff [on_compaction: false, context_tokens: nil, landings: nil]
  @standing [overflow: :ask, base_moved: :ask, reserve: [:critical], split_depth: 2]

  @skills [
    code: "openspec-apply-change",
    plan: "openspec-propose",
    replan: "openspec-update-change",
    review: "lagrange-reviewer"
  ]

  @impl true
  def key, do: :loop

  @doc false
  @spec keys() :: [atom()]
  def keys, do: Keyword.keys(@defaults)

  @doc false
  def stores, do: Lagrange.Loop.State.stores()

  @impl true
  def lane_claim(root, change, branch) do
    case Lagrange.Loop.Claims.claim(root, change, branch) do
      :ok ->
        :ok

      {:taken, holder} ->
        {:error, "#{change} is claimed by #{holder}"}

      :error ->
        {:error, "no claim taken: remote did not answer"}
    end
  end

  @impl true
  def lane_changes(root, name), do: Lagrange.Loop.LaneQueue.changes(root, name)

  @impl true
  def loop_tasks(root, change), do: Lagrange.Loop.Claims.loop_tasks(root, change)

  @impl true
  def lane_build(root, dir) do
    with {:ok, profile} <- Lagrange.Loop.HostProfile.load(root),
         %{warm: warm} <- Lagrange.Loop.HostProfile.pool(profile),
         {:ok, common} <-
           Lagrange.Loop.Git.run(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"]) do
      Lagrange.Loop.Warm.lend(
        warm,
        Path.dirname(common),
        &(Gatehouse.OpenSpec.LaneNew.clone_in(&1, dir) == :ok)
      )
    else
      _ -> false
    end
  end

  @impl true
  def validate(section) do
    section = Keyword.validate!(section, @defaults)
    {section, scout} = scout_model!(section)
    models = models!(Keyword.fetch!(section, :models))
    tiers = tiers!(section[:tiers], models)
    models = light_reviewer!(models, tiers, Keyword.fetch!(section, :models)[:light_reviewer])
    brief!(section[:brief])
    Enum.each(@radii, &standard_independent!(models, tiers, &1))
    budget!(section[:session_tokens], models)

    section
    |> Keyword.put(:models, models)
    |> Keyword.put(:scout_model, scout)
    |> Keyword.put(:tiers, tiers)
    |> Keyword.put(:ladder, Lagrange.Loop.Turn.Ladder.check!(section[:ladder], tiers))
    |> Keyword.put(:lanes, lanes!(section[:lanes]))
    |> Keyword.put(:gate_waits, gate_waits!(section[:gate_waits]))
    |> Keyword.put(:load_per_core, load_per_core!(section[:load_per_core]))
    |> Keyword.update!(:budget, &budget_setting!/1)
    |> Keyword.update!(:skills, &Keyword.merge(@skills, &1))
    |> Keyword.update!(:finish, &Keyword.merge([shape: [], critical: [], merged: []], &1))
    |> Keyword.update!(:staging, &staging!/1)
    |> Keyword.update!(:health, &health!/1)
    |> Keyword.update!(:vitals, &vitals!/1)
    |> Keyword.update!(:orchestrator, &orchestrator!/1)
    |> Keyword.update!(:fleet, &fleet!/1)
    |> Keyword.update!(:archive, &archive!/1)
    |> Keyword.update!(:archive_gate, &archive_gate!/1)
    |> Keyword.update!(:standing, &standing!/1)
    |> Keyword.update!(:prepare, &prepare!/1)
    |> Keyword.update!(:after_landing, &after_landing!/1)
    |> Keyword.update!(:code_paths, &globs!(&1, :code_paths))
    |> Keyword.update!(:public, &public!/1)
    |> Keyword.update!(:config_dir, &config_dir!/1)
    |> Keyword.update!(:read_only, &read_only!/1)
    |> Keyword.update!(:land, &land!/1)
    |> Keyword.update!(:agent_share, &agent_share!/1)
    |> Keyword.update!(:task_gate, &task_gate!/1)
    |> Keyword.update!(:coder_rules, &coder_rules!/1)
    |> Keyword.update!(:placement, &placement!/1)
    |> Keyword.update!(:reviewer_apart, &reviewer_apart!/1)
    |> Keyword.update!(:switch_after, &switch_after!/1)
    |> plan_approval!()
    |> turn_waits!()
    |> worktree_ttl!()
    |> batching!()
    |> idle_rounds!()
    |> bash_output_chars!()
    |> silent_stop_after!()
    |> turn_kinds!()
  end

  @doc """
  The scout model of a coder turn under `config`, `nil` when it has none:
  `models: [scout: nil]`, or `turn_waits: :allow`, which leaves out the hook
  that confines the subagent (`coding-loop/FR-2160`).
  """
  @spec scout(keyword()) :: String.t() | nil
  def scout(config), do: if(config[:turn_waits] != :allow, do: config[:scout_model])

  @doc """
  The round cap of a coder turn under `config` (`coding-loop/FR-1650`,
  `coding-loop/FR-2068`): the `idle_rounds:` setting, whatever the session
  budget, `nil` when `false`.
  """
  @spec idle_rounds(keyword()) :: pos_integer() | nil
  def idle_rounds(config) do
    case config[:idle_rounds] do
      false -> nil
      n when is_integer(n) -> n
    end
  end

  # coding-loop/FR-2179: the product's turn kinds, checked with the platform's before a task is picked.
  defp turn_kinds!(section) do
    case section[:turn_kinds] do
      kinds when is_list(kinds) ->
        Lagrange.Loop.Turn.Registry.check!(section)
        section

      other ->
        raise ArgumentError, "loop: [turn_kinds: #{inspect(other)}] is not a list of modules"
    end
  end

  defp idle_rounds!(section) do
    case section[:idle_rounds] do
      n when n == false or (is_integer(n) and n > 0) ->
        section

      other ->
        raise ArgumentError,
              "loop: [idle_rounds: #{inspect(other)}] is neither a positive integer nor false"
    end
  end

  defp scout_model!(section) do
    {scout, models} =
      case Keyword.fetch(section[:models], :scout) do
        {:ok, scout} -> {scout, Keyword.delete(section[:models], :scout)}
        :error -> {section[:scout_model], section[:models]}
      end

    unless is_nil(scout) or (is_binary(scout) and scout != ""),
      do:
        raise(
          ArgumentError,
          "loop: [models: [scout: #{inspect(scout)}]] is neither a model name nor nil"
        )

    {Keyword.put(section, :models, models), scout}
  end

  defp bash_output_chars!(section) do
    case section[:bash_output_chars] do
      n when is_integer(n) and n > 0 ->
        section

      other ->
        raise ArgumentError,
              "loop: [bash_output_chars: #{inspect(other)}] is not a positive integer"
    end
  end

  defp coder_rules!(rules) when is_list(rules) and length(rules) > 30,
    do: raise(ArgumentError, "loop: [coder_rules:] lists #{length(rules)} rules, more than 30")

  defp coder_rules!(rules) when is_list(rules) do
    for rule <- rules do
      case rule do
        {name, fix} when is_binary(name) and is_binary(fix) ->
          if String.length(fix) > 200,
            do:
              raise(
                ArgumentError,
                "loop: [coder_rules:] #{name}: its fix is longer than 200 characters"
              )

          rule

        other ->
          raise ArgumentError,
                "loop: [coder_rules:] #{inspect(other)} is not a pair of strings {name, fix}"
      end
    end
  end

  defp coder_rules!(other),
    do: raise(ArgumentError, "loop: [coder_rules: #{inspect(other)}] is not a list")

  @doc """
  The silence bound of a live run under the load hold (`coding-loop/FR-1993`),
  in seconds: the `silent_stop_after:` setting, four times `limit_wait` when
  `nil`, `nil` when `false`.
  """
  @spec silent_stop_after(keyword()) :: integer() | nil
  def silent_stop_after(config) do
    case config[:silent_stop_after] do
      false -> nil
      n when is_integer(n) -> n
      nil -> if is_integer(config[:limit_wait]), do: 4 * config[:limit_wait]
    end
  end

  defp silent_stop_after!(section) do
    case section[:silent_stop_after] do
      n when is_nil(n) or n == false or is_integer(n) ->
        section

      other ->
        raise ArgumentError,
              "loop: [silent_stop_after: #{inspect(other)}] is neither an integer, nil nor false"
    end
  end

  # `batch_rule:`, `batch_affinity:` (`coding-loop/FR-347`) and
  # `line_affinity:` (`coding-loop/FR-349`) and `batch_rotate:` (`coding-loop/FR-350`).
  defp batching!(section) do
    unless section[:batch_rotate] in [false, nil, true, :rule],
      do:
        raise(
          ArgumentError,
          "loop: [batch_rotate: #{inspect(section[:batch_rotate])}] is neither a boolean nor :rule"
        )

    unless section[:batch_rule] in [:affinity, :overlap],
      do:
        raise(
          ArgumentError,
          "loop: [batch_rule: #{inspect(section[:batch_rule])}] is neither :affinity nor :overlap"
        )

    section |> share!(:batch_affinity) |> share!(:line_affinity)
  end

  defp share!(section, key) do
    value = section[key]

    if is_number(value) and value > 0 and value <= 1,
      do: section,
      else:
        raise(
          ArgumentError,
          "loop: [#{key}: #{inspect(value)}] is not a number above 0 and at most 1"
        )
  end

  # `staging:` (`coding-loop/FR-045`): the inventory host the watch deploys a
  # stable base to, the quiet window in minutes, the smoke commands and the
  # product's deploy command (`coding-loop/FR-309`).
  defp staging!(section) do
    section = Keyword.validate!(section, @staging)

    cond do
      not (is_integer(section[:quiet_minutes]) and section[:quiet_minutes] >= 0) ->
        raise ArgumentError,
              "loop: [staging: [quiet_minutes: #{inspect(section[:quiet_minutes])}]] is not a whole number of minutes"

      not (is_list(section[:smoke]) and Enum.all?(section[:smoke], &is_binary/1)) ->
        raise ArgumentError,
              "loop: [staging: [smoke: #{inspect(section[:smoke])}]] is not a list of commands"

      not (is_nil(section[:deploy]) or
               (is_list(section[:deploy]) and section[:deploy] != [] and
                  Enum.all?(section[:deploy], &is_binary/1))) ->
        raise ArgumentError,
              "loop: [staging: [deploy: #{inspect(section[:deploy])}]] is not a command's argv, a non-empty list of strings"

      reason = release_refusal(section) ->
        raise ArgumentError, "loop: [staging: [release: ...]] " <> reason

      true ->
        section
        |> Keyword.update!(:host, &(&1 && to_string(&1)))
        |> Keyword.update!(:release, &(&1 && Keyword.merge(@release, &1)))
    end
  end

  defp archive!(commands) do
    if is_list(commands) and Enum.all?(commands, &is_binary/1),
      do: commands,
      else:
        raise(
          ArgumentError,
          "loop: [archive: #{inspect(commands)}] is not a list of commands"
        )
  end

  defp archive_gate!(commands) do
    if is_list(commands) and Enum.all?(commands, &is_binary/1),
      do: commands,
      else:
        raise(
          ArgumentError,
          "loop: [archive_gate: #{inspect(commands)}] is not a list of commands"
        )
  end

  defp prepare!(commands) do
    if is_list(commands) and Enum.all?(commands, &argv?/1),
      do: commands,
      else:
        raise(
          ArgumentError,
          "loop: [prepare: #{inspect(commands)}] is not a list of mix commands, each a list of arguments"
        )
  end

  defp after_landing!(commands) do
    if is_list(commands) and Enum.all?(commands, &argv?/1),
      do: commands,
      else:
        raise(
          ArgumentError,
          "loop: [after_landing: #{inspect(commands)}] is not a list of commands, each a list of arguments"
        )
  end

  defp public!(url) when is_nil(url) or (is_binary(url) and url != ""), do: url

  defp public!(url),
    do: raise(ArgumentError, "loop: [public: #{inspect(url)}] is not a repository URL")

  defp fleet!(section) do
    section = Keyword.validate!(section, @fleet)

    cond do
      not (is_nil(section[:file]) or (is_binary(section[:file]) and section[:file] != "")) ->
        raise ArgumentError, "loop: [fleet: [file: #{inspect(section[:file])}]] is not a path"

      not (is_map(section[:checkouts]) and
               Enum.all?(section[:checkouts], fn {k, v} -> is_binary(k) and is_binary(v) end)) ->
        raise ArgumentError,
              "loop: [fleet: [checkouts: #{inspect(section[:checkouts])}]] is not a map of product to directory"

      true ->
        section
    end
  end

  defp globs!(paths, key) do
    if is_list(paths) and Enum.all?(paths, &is_binary/1),
      do: paths,
      else:
        raise(
          ArgumentError,
          "loop: [#{key}: #{inspect(paths)}] is not a list of path globs"
        )
  end

  # `staging: [release:]` (`coding-loop/FR-398`, `coding-loop/FR-400`): the row, the
  # release directory inside the worktree, the build argv and its env pairs.
  defp release_refusal(section), do: release_refusal(section[:release], section[:deploy])

  defp release_refusal(nil, _deploy), do: nil

  defp release_refusal(release, deploy) do
    release = if Keyword.keyword?(release), do: release, else: nil

    cond do
      is_nil(release) ->
        "is not a keyword list"

      deploy != nil ->
        "cannot be set together with deploy:"

      Keyword.keys(release) -- [:row, :dir, :build, :env] != [] ->
        "takes only row:, dir:, build: and env:"

      not (is_binary(release[:row]) and release[:row] =~ ~r/^[a-z][a-z0-9-]*$/) ->
        "needs row:, a lowercase account name"

      not (is_binary(release[:dir]) and release[:dir] != "" and
             Path.type(release[:dir]) == :relative and ".." not in Path.split(release[:dir])) ->
        "needs dir:, a path inside the worktree"

      not (Keyword.get(release, :build, ["mix", "release", "--overwrite"]) |> argv?()) ->
        "build: is not a command's argv"

      not (Keyword.get(release, :env, [])
           |> Enum.all?(&match?({a, b} when is_binary(a) and is_binary(b), &1))) ->
        "env: is not a list of {name, value} string pairs"

      true ->
        nil
    end
  end

  defp argv?(argv), do: is_list(argv) and argv != [] and Enum.all?(argv, &is_binary/1)

  @no_nil [
    :unit_retries,
    :tail_lines,
    :stall_retries,
    :stall_cooldown_minutes,
    :failed_retries,
    :failed_retry_hours,
    :machine_retries,
    :machine_backoff_minutes
  ]

  defp vitals!(section) do
    section = Keyword.merge(@vitals, Keyword.validate!(section, @vitals))

    for {key, value} <- section, not (is_number(value) and value >= 0) do
      raise ArgumentError, "loop: [vitals: [#{key}: #{inspect(value)}]] is not a number >= 0"
    end

    unless is_integer(section[:minutes]) and section[:minutes] > 0,
      do:
        raise(
          ArgumentError,
          "loop: [vitals: [minutes: #{inspect(section[:minutes])}]] is not a positive whole number"
        )

    section
  end

  defp health!(section) do
    section = Keyword.validate!(section, @health)

    use = section[:idle_use]

    if not (is_number(use) and use >= 0 and use <= 1) do
      raise ArgumentError,
            "loop: [health: [idle_use: #{inspect(use)}]] is not a share from 0 to 1"
    end

    if not (is_nil(section[:host_repo]) or is_binary(section[:host_repo])) do
      raise ArgumentError,
            "loop: [health: [host_repo: #{inspect(section[:host_repo])}]] is not a path"
    end

    for {key, value} <- Keyword.drop(section, [:idle_use, :host_repo]),
        not (is_integer(value) and value >= 0),
        value != nil or key in @no_nil do
      raise ArgumentError,
            "loop: [health: [#{key}: #{inspect(value)}]] is not a whole number >= 0"
    end

    section
  end

  # `orchestrator:` (`coding-loop/FR-196`): the byte cap of the brief's body
  # and the minutes within which an act names its person on the presence line;
  # `delegate_after:` (`coding-loop/FR-702`), the count of a repeated decision
  # shape that the skill proposes to delegate.
  # `handoff:` (`coding-loop/FR-198`) holds the three hand-off triggers, each
  # `nil` for off: `on_compaction:` a boolean, `context_tokens:` and
  # `landings:` positive whole numbers.
  defp orchestrator!(section) do
    section = Keyword.validate!(section, @orchestrator)

    for {key, value} <- section,
        key not in [:handoff, :window, :objectives],
        not (is_integer(value) and value > 0),
        not (key == :runway_hours and is_nil(value)) do
      raise ArgumentError,
            "loop: [orchestrator: [#{key}: #{inspect(value)}]] is not a positive whole number"
    end

    section
    |> Keyword.update!(:handoff, &handoff!/1)
    |> Keyword.update!(:window, &window!/1)
    |> Keyword.update!(:objectives, &objectives!/1)
  end

  defp window!(section) do
    section = Keyword.validate!(section, @window)

    for {key, value} <- section, value != nil, not (is_integer(value) and value > 0) do
      raise ArgumentError,
            "loop: [orchestrator: [window: [#{key}: #{inspect(value)}]]] is not a positive whole number or nil"
    end

    section
  end

  defp objectives!(section) do
    for {key, value} <- section,
        key not in @objectives or not (is_integer(value) and value >= 0) do
      raise ArgumentError,
            "loop: [orchestrator: [objectives: [#{key}: #{inspect(value)}]]] is not one of #{inspect(@objectives)} with a whole number >= 0"
    end

    section
  end

  defp handoff!(section) do
    section = Keyword.validate!(section, @handoff)

    for {key, value} <- section, value != nil do
      valid =
        if key == :on_compaction, do: is_boolean(value), else: is_integer(value) and value > 0

      if not valid do
        kind =
          if key == :on_compaction,
            do: "true, false or nil",
            else: "a positive whole number or nil"

        raise ArgumentError,
              "loop: [orchestrator: [handoff: [#{key}: #{inspect(value)}]]] is not #{kind}"
      end
    end

    section
  end

  defp standing!(section) do
    section = Keyword.validate!(section, @standing)
    section = for {key, _} <- @standing, do: {key, section[key]}

    choice!(:overflow, section[:overflow], [:ask, :split])
    choice!(:base_moved, section[:base_moved], [:ask, :merge])

    reserve = section[:reserve]

    unless is_list(reserve) and Enum.all?(reserve, &(&1 in @radii)),
      do:
        raise(
          ArgumentError,
          "loop: [standing: [reserve: #{inspect(reserve)}]] is not a list of #{inspect(@radii)}"
        )

    depth = section[:split_depth]

    unless is_integer(depth) and depth >= 1,
      do:
        raise(
          ArgumentError,
          "loop: [standing: [split_depth: #{inspect(depth)}]] is not a whole number, 1 or more"
        )

    section
  end

  defp choice!(key, value, allowed) do
    if value not in allowed,
      do:
        raise(
          ArgumentError,
          "loop: [standing: [#{key}: #{inspect(value)}]] is not one of #{inspect(allowed)}"
        )
  end

  # `config :lagrange_loop, room: :off` (the package's tests): `Lagrange.Loop.Room`
  # reads only the readers a caller names.
  @doc false
  @spec room() :: :on | :off
  def room, do: Application.get_env(:lagrange_loop, :room, :on)

  @doc """
  The validated `loop:` section of `.gatehouse.exs` under `root`, defaults filled in.
  Without a `push:` of its own it takes the host profile's, where `origin` is
  the host's mirror (`coding-loop/FR-1545`), and with the default `task_gate:` the
  host profile's `:end` (`coding-loop/FR-12494`).
  """
  @spec load(Path.t()) :: keyword()
  def load(root) do
    section = Gatehouse.Config.get(:loop, nil, root) || validate([])

    section =
      if section[:task_gate] == :async and Lagrange.Loop.HostProfile.own_tests?(),
        do: Keyword.put(section, :task_gate, :end),
        else: section

    if is_nil(section[:push]) and Lagrange.Loop.HostProfile.push?() and
         Lagrange.Loop.Land.mirror(root) == :ok,
       do: Keyword.put(section, :push, true),
       else: section
  end

  # The default account's agent CLI configuration directory of `config`:
  # `config_dir:`, or `~/.claude` of the user the loop runs as
  # (`coding-loop/FR-471`). The package's own read, kept off the extension
  # surface.
  @doc false
  @spec config_dir(keyword()) :: Path.t()
  def config_dir(config),
    do: config[:config_dir] || Path.join(System.user_home!(), ".claude")

  defp read_only!(gates) do
    if is_list(gates) and Enum.all?(gates, &is_binary/1),
      do: gates,
      else: raise(ArgumentError, "loop: [read_only:] is a list of gate names: #{inspect(gates)}")
  end

  # coding-loop/FR-188: `placement:` names per role (planner, coder, reviewer)
  # either `kinds:` or `providers:`, in order.
  defp placement!(nil), do: nil

  defp placement!(placement) do
    valid =
      Keyword.keyword?(placement) and
        Enum.all?(placement, fn {role, entry} ->
          role in [:planner, :coder, :reviewer] and Keyword.keyword?(entry) and
            match?([_], Keyword.keys(entry)) and
            Enum.all?(entry, fn
              {:kinds, [_ | _] = kinds} -> Enum.all?(kinds, &is_atom/1)
              {:providers, [_ | _] = names} -> Enum.all?(names, &(is_binary(&1) and &1 != ""))
              _ -> false
            end)
        end)

    if valid,
      do: placement,
      else:
        raise(
          ArgumentError,
          "loop: [placement:] names per role (planner, coder, reviewer) one of kinds: [...] or providers: [...]: #{inspect(placement)}"
        )
  end

  defp reviewer_apart!(v) when v in [false, :provider, :kind], do: v

  defp reviewer_apart!(v),
    do: raise(ArgumentError, "loop: [reviewer_apart: #{inspect(v)}] is false, :provider or :kind")

  defp switch_after!(v) when is_integer(v) and v >= 0, do: v

  defp switch_after!(v),
    do:
      raise(
        ArgumentError,
        "loop: [switch_after: #{inspect(v)}] is seconds, a non-negative integer"
      )

  defp task_gate!(mode) when mode in [:sync, :async, :end], do: mode

  defp task_gate!(mode),
    do: raise(ArgumentError, "loop: [task_gate: #{inspect(mode)}] is :sync, :async or :end")

  # `land:` (`coding-loop/FR-598`, `coding-loop/FR-599`).
  defp land!(section) do
    section = Keyword.validate!(section, @land)

    cond do
      not is_boolean(section[:auto]) ->
        raise ArgumentError, "loop: [land: [auto: #{inspect(section[:auto])}]] is not a boolean"

      not is_boolean(section[:handoff]) ->
        raise ArgumentError,
              "loop: [land: [handoff: #{inspect(section[:handoff])}]] is not a boolean"

      not (is_nil(section[:intake]) or (is_binary(section[:intake]) and section[:intake] != "")) ->
        raise ArgumentError,
              "loop: [land: [intake:]] is a branch prefix or nil: #{inspect(section[:intake])}"

      true ->
        section
    end
  end

  defp config_dir!(nil), do: nil

  defp config_dir!(dir) when is_binary(dir) and dir != "" do
    if String.contains?(dir, "@"),
      do:
        raise(
          ArgumentError,
          "loop: [config_dir:] may not contain @, which separates an account from a model family in a limit hold (coding-loop/FR-2168): #{dir}"
        )

    Path.expand(dir)
  end

  defp config_dir!(other),
    do:
      raise(
        ArgumentError,
        "loop: [config_dir:] is the agent CLI's configuration directory of the default account, a path or nil: #{inspect(other)}"
      )

  @doc "The model entry of `role` for a change of blast radius `radius`."
  @spec model(keyword(), atom(), atom()) :: keyword() | nil
  def model(config, role, radius), do: config |> Keyword.fetch!(:models) |> get_in([role, radius])

  @doc """
  The entry of `tier` for a change of blast radius `radius` (`coding-loop/FR-2157`):
  a model entry, `:runner`, or `nil` for a tier the table does not name.
  """
  @spec tier(keyword(), String.t() | atom() | nil, atom()) :: keyword() | :runner | nil
  def tier(_config, nil, _radius), do: nil

  def tier(config, name, radius) when is_binary(name) do
    case Enum.find(Keyword.keys(config[:tiers] || []), &(Atom.to_string(&1) == name)) do
      nil -> nil
      atom -> tier(config, atom, radius)
    end
  end

  def tier(config, name, radius) when is_atom(name) do
    case (config[:tiers] || [])[name] do
      :runner -> :runner
      nil -> nil
      by_radius -> by_radius[radius]
    end
  end

  @doc "Whether `name` is a model some role of `config` runs on."
  @spec named_model?(keyword(), String.t()) :: boolean()
  def named_model?(config, name) do
    Enum.any?(config[:models] ++ (config[:tiers] || []), fn
      {_role, :runner} -> false
      {_role, by_radius} -> Enum.any?(by_radius, fn {_radius, entry} -> entry[:model] == name end)
    end)
  end

  # `turn_waits:` (`coding-loop/FR-481`).
  defp worktree_ttl!(section) do
    days = section[:worktree_ttl_days]

    unless is_integer(days) and days >= 1,
      do:
        raise(
          ArgumentError,
          "loop: [worktree_ttl_days: #{inspect(days)}] is not a whole number of days, 1 or more"
        )

    section
  end

  defp turn_waits!(section) do
    if section[:turn_waits] in [:deny, :allow],
      do: section,
      else:
        raise(
          ArgumentError,
          "loop: [turn_waits: #{inspect(section[:turn_waits])}] is neither :deny nor :allow"
        )
  end

  defp plan_approval!(section) do
    if section[:plan_approval] in [:auto, :human],
      do: section,
      else:
        raise(
          ArgumentError,
          "loop: [plan_approval: #{inspect(section[:plan_approval])}] is neither :auto nor :human"
        )
  end

  defp models!(models) do
    models = Keyword.validate!(models, Enum.map(@roles, &{&1, nil}))

    coder =
      per_radius!(
        :coder,
        models[:coder] || raise(ArgumentError, "loop: [models: [coder:]] is required")
      )

    fallback =
      per_radius!(
        :fallback,
        models[:fallback] || raise(ArgumentError, "loop: [models: [fallback:]] is required")
      )

    planner = per_radius!(:planner, models[:planner] || [model: "opus", effort: "high"])
    reviewer = if models[:reviewer], do: per_radius!(:reviewer, models[:reviewer]), else: fallback

    standard_reviewer =
      per_radius!(
        :standard_reviewer,
        models[:standard_reviewer] ||
          [
            contained: [model: "opus", effort: "medium"],
            coupled: [model: "opus", effort: "medium"],
            critical: [model: "opus", effort: "high"]
          ]
      )

    mechanical =
      if models[:mechanical],
        do: [mechanical: per_radius!(:mechanical, models[:mechanical])],
        else: []

    resolved =
      [
        coder: coder,
        planner: planner,
        reviewer: reviewer,
        fallback: fallback,
        standard_reviewer: standard_reviewer
      ] ++ mechanical

    Enum.each(@radii, &independent!(resolved, &1))
    resolved
  end

  # `coding-loop/FR-2157`: the tier table, each tier's entry by radius or `:runner`.
  defp tiers!(tiers, models) do
    unless Keyword.keyword?(tiers),
      do: raise(ArgumentError, "loop: [tiers:] is a keyword of tier entries: #{inspect(tiers)}")

    tiers =
      case models[:mechanical] do
        nil -> tiers
        by_radius -> Keyword.put(tiers, :mechanical, by_radius)
      end

    names = Enum.uniq(Keyword.keys(@tiers) ++ Keyword.keys(tiers))
    Enum.map(names, &{&1, tier!(&1, tiers[&1], @tiers[&1])})
  end

  defp tier!(_tier, nil, :runner), do: :runner
  defp tier!(_tier, :runner, _default), do: :runner
  defp tier!(tier, nil, default), do: tier!(tier, default, nil)

  defp tier!(tier, entry, default) do
    if radius_list?(entry) do
      unknown = Keyword.keys(entry) -- @radii

      if unknown != [],
        do:
          raise(
            ArgumentError,
            "loop: [tiers: [#{tier}:]] names radii #{inspect(unknown)}; the radii are #{inspect(@radii)}"
          )

      Enum.map(@radii, fn radius ->
        case entry[radius] || radius_default(default, radius) do
          nil ->
            raise ArgumentError,
                  "loop: [tiers: [#{tier}:]] names no entry for the radius #{radius} and the tier has no default"

          e ->
            {radius, tier_entry!(tier, e)}
        end
      end)
    else
      Enum.map(@radii, &{&1, tier_entry!(tier, entry)})
    end
  end

  defp radius_default(nil, _radius), do: nil
  defp radius_default(:runner, _radius), do: nil

  defp radius_default(default, radius) do
    if radius_list?(default), do: default[radius], else: default
  end

  defp tier_entry!(tier, entry) do
    entry!(:tier, entry)
  rescue
    ArgumentError ->
      reraise ArgumentError,
              "loop: [tiers: [#{tier}:]] is not a model entry naming a model: #{inspect(entry)}",
              __STACKTRACE__
  end

  defp standard_independent!(models, tiers, radius) do
    reviewer = get_in(models, [:standard_reviewer, radius, :model])

    case tiers[:standard] do
      :runner ->
        :ok

      standard ->
        if reviewer == standard[radius][:model],
          do:
            raise(
              ArgumentError,
              "loop: [models: [standard_reviewer:]] and [tiers: [standard:]] both run on #{reviewer} for the radius #{radius}; " <>
                "the standard_reviewer must run on another model than the tier it checks"
            )
    end
  end

  # `coding-loop/FR-2165`: the light reviewer checks `gate` and `mechanical` work, so it must
  # run on another model than the `mechanical` entry. A set one on that model is refused; the
  # default on it is dropped, and those reviews take the entry `coding-loop/FR-2157` picks.
  defp light_reviewer!(models, tiers, given) do
    light = per_radius!(:light_reviewer, given || @light_reviewer)

    same =
      for radius <- @radii,
          mechanical = tiers[:mechanical],
          mechanical != :runner,
          light[radius][:model] == mechanical[radius][:model],
          do: radius

    cond do
      same == [] ->
        models ++ [light_reviewer: light]

      given ->
        radius = hd(same)

        raise ArgumentError,
              "loop: [models: [light_reviewer:]] and the mechanical entry both run on " <>
                "#{light[radius][:model]} for the radius #{radius}; " <>
                "the light_reviewer must run on another model than the tier it checks"

      true ->
        models
    end
  end

  defp brief!(on) when is_boolean(on), do: :ok

  defp brief!(other),
    do:
      raise(
        ArgumentError,
        "loop: [brief:] is true to brief a thin deep task before its coder, or false: #{inspect(other)}"
      )

  defp per_radius!(role, entry) do
    if radius_list?(entry) do
      missing = @radii -- Keyword.keys(entry)

      if missing != [] or Keyword.keys(entry) -- @radii != [],
        do:
          raise(
            ArgumentError,
            "loop: [models: [#{role}:]] by blast radius must name exactly #{inspect(@radii)}"
          )

      Enum.map(@radii, &{&1, entry!(role, entry[&1])})
    else
      Enum.map(@radii, &{&1, entry!(role, entry)})
    end
  end

  defp radius_list?(entry),
    do:
      Keyword.keyword?(entry) and entry != [] and Enum.any?(Keyword.keys(entry), &(&1 in @radii))

  defp entry!(role, name) when is_binary(name), do: entry!(role, model: name)

  defp entry!(role, entry) when is_list(entry) do
    unless is_binary(entry[:model]),
      do: raise(ArgumentError, "loop: [models: [#{role}:]] names no model: #{inspect(entry)}")

    effort!(role, entry[:model], entry[:effort])
    Keyword.merge([effort: nil, window: 1_000_000, max_output: 64_000], entry)
  end

  defp entry!(role, other),
    do: raise(ArgumentError, "loop: [models: [#{role}:]] is not a model entry: #{inspect(other)}")

  defp effort!(role, model, effort) do
    case Lagrange.Models.row(model) do
      :unknown ->
        Logger.warning(
          "loop: [models: [#{role}:]] runs #{model}, which the model table does not know"
        )

      %{efforts: efforts} ->
        if effort != nil and to_string(effort) not in efforts,
          do:
            raise(
              ArgumentError,
              "loop: [models: [#{role}:]] effort #{inspect(effort)} is not one #{model} accepts: #{inspect(efforts)}"
            )
    end
  end

  defp independent!(models, radius) do
    for {role, checked} <- [reviewer: :coder, fallback: :coder, reviewer: :planner],
        model = get_in(models, [role, radius, :model]),
        model == get_in(models, [checked, radius, :model]) do
      raise ArgumentError,
            "loop: [models: [#{role}:]] and [models: [#{checked}:]] both run on #{model} for the radius #{radius}; " <>
              "the #{role} must run on another model than the role it checks"
    end
  end

  defp gate_waits!(nil), do: nil
  defp gate_waits!(n) when is_integer(n) and n > 0, do: n

  defp gate_waits!(value),
    do:
      raise(
        ArgumentError,
        "loop: [gate_waits:] must be a positive integer, got #{inspect(value)}"
      )

  defp lanes!(nil), do: nil
  defp lanes!(n) when is_integer(n) and n > 0, do: n

  defp lanes!(other),
    do:
      raise(
        ArgumentError,
        "loop: [lanes:] is the machine's limit of turns at once, a positive integer: #{inspect(other)}"
      )

  defp load_per_core!(nil), do: nil
  defp load_per_core!(x) when is_number(x) and x > 0, do: x

  defp load_per_core!(other),
    do:
      raise(
        ArgumentError,
        "loop: [load_per_core:] is the load per core status shows, a positive number or nil: #{inspect(other)}"
      )

  defp agent_share!(section) do
    section = Keyword.validate!(section, Lagrange.Loop.AgentShare.defaults())
    window = section[:window_s]

    if not (is_integer(window) and window > 0),
      do:
        raise(
          ArgumentError,
          "loop: [agent_share: [window_s: #{inspect(window)}]] is not a whole number > 0"
        )

    for key <- [:foreign_share, :loops_reserved],
        v = section[key],
        not (is_number(v) and v >= 0 and v <= 1),
        do:
          raise(
            ArgumentError,
            "loop: [agent_share: [#{key}: #{inspect(v)}]] is not a share from 0 to 1"
          )

    section
  end

  defp budget_setting!(budget) do
    budget = Keyword.validate!(budget, weekly_tokens: nil, reserve: nil, weights: [], prices: [])

    budget
    |> Keyword.update!(:weights, &Lagrange.Loop.Weights.validate!/1)
    |> Keyword.update!(:prices, &Lagrange.Loop.Prices.validate!/1)
  end

  defp budget!(tokens, models) do
    for {role, by_radius} <- models, {radius, entry} <- by_radius do
      room = entry[:window] - entry[:max_output]

      if tokens > room,
        do:
          raise(
            ArgumentError,
            "loop: [session_tokens: #{tokens}] exceeds what #{entry[:model]} " <>
              "(#{role}, #{radius}) holds: #{tokens} > #{room}, its window " <>
              "#{entry[:window]} less its output reserve #{entry[:max_output]}"
          )
    end

    :ok
  end
end
