defmodule Lagrange.Loop.Config do
  @moduledoc """
  The `loop:` section of `.gatehouse.exs` (`coding-loop/FR-022`,
  `coding-loop/FR-052`), declared under `extensions:`. Its keys are listed
  at `@defaults`; `models:` holds `coder:`, `planner:`, `reviewer:`, `mechanical:` (the model of a
  task marked `{tier: mechanical}`, default `"sonnet"`, `coding-loop/FR-1952`) and
  `fallback:`, each one model entry or one per blast radius. `staging:`
  holds `host:` (an inventory host; none deploys nothing), `quiet_minutes:`
  (default 30), `smoke:`, the commands run after a staging deploy
  (`coding-loop/FR-045`), and `deploy:`, the argv run in place of
  `mix host.deploy` (`coding-loop/FR-309`), or `release:` (`row:`, `dir:`,
  `build:`, `env:`), a build and `lagrange-serve` install (`coding-loop/FR-398`). `health:` holds `stall_minutes:` (default 30),
  `red_minutes:` (default 120), each `nil` for no item, `unit_retries:`
  (default 1) and `tail_lines:` (default 40), the thresholds of the
  watch's health items (`coding-loop/FR-272` to `coding-loop/FR-274`), and
  `stall_retries:` (default 2) and `stall_cooldown_minutes:` (default 30),
  how often and how soon the watch starts a stalled change again once its
  base moved (`coding-loop/FR-476`), `failed_retries:` (default 1) and
  `failed_retry_hours:` (default 6), how often and how soon the watch starts
  a failed change again (`coding-loop/FR-665`), and `idle_use:` (default 0.5)
  and `parked_minutes:` (default 30, `nil` for no item), the share of the
  host's capacity below which, and the age of the oldest ask from which, a
  host is idle behind asks (`coding-loop/FR-431`). `archive:` lists the commands run on
  the archived tree before the archive commit (`coding-loop/FR-270`).
  `prepare:` lists mix commands, each a list of arguments, a slot runs
  after its `compile` when it is prepared (`coding-loop/FR-645`).
  `stale_after:` (default 300) is the seconds a running loop's key lives
  without a renewal before the watch reaps the loop (`coding-loop/FR-301`).
  `after_landing:` lists commands, each a list of arguments, the watch runs
  in the checkout once per new base head (`coding-loop/FR-684`).
  `code_paths:` lists the path globs of the loop's own code, whose landing
  the watch follows in the checkout (`coding-loop/FR-966`); `[]` turns the
  follow off.
  `lanes:`, `plan:` and
  `budget: [weekly_tokens:, reserve:]` are the machine budgets a host
  profile may replace on its host (`coding-loop/FR-140`). `load_per_core:`
  (default 2.0, `nil` for off) is the load per core `status` shows beside the
  host profile's (`coding-loop/FR-523`); no coder or reviewer turn waits on
  the host's load (`coding-loop/FR-1917`). `orchestrator:`
  holds `brief_bytes:` (default 8192), the cap of the brief's body, and
  `presence_minutes:` (default 30), the window of its presence line
  (`coding-loop/FR-196`), and `handoff: [on_compaction:, context_tokens:,
  landings:]` (defaults true, 250000 and 5, each `nil` for off), the
  triggers of `handoff --check` (`coding-loop/FR-198`).

  A model entry is a model name or a keyword list with `model:` and
  optionally `effort:`, `window:` (its context window, default 1000000),
  `max_output:` (its output reserve, default 64000), `max_turns:` and
  `max_budget_usd:`.

  `worktree_ttl_days:` (default 3) is the age after which `gc` removes the
  worktree of no live run, saving its uncommitted changes on
  `refs/loop-attic/<branch>` and keeping the branch (`coding-loop/FR-353`).
  `claim_lapse_hours:` (default 6) is how long a claim on a change holds
  without a refresh before it lapses `idle` (`coding-loop/FR-344`).
  `slot_wait_minutes:` (default 30, `nil` for no deadline) is how long a
  loop waits for a slot of a full pool before it ends `stalled`
  (`coding-loop/FR-586`).
  `delivery_begin_minutes:` (default 15) is how long an answer's delivery
  may take from its unit's start until its command begins, and
  `delivery_wall_minutes:` (default 180) how long a delivery may run at
  all; the watch ends a delivery past either (`coding-loop/FR-1976`).
  `silent_stop_after:` (default `nil`, derived; `false` turns it off) is how
  many seconds a live run unit with no agent process may record nothing while
  the load hold stands before the watch ends it (`coding-loop/FR-1993`); the
  derived bound is four times `limit_wait` (7200 at 1800), past the load wait
  of `coding-loop/FR-885`, so a run that waits by design reports first.
  `read_only:` (default `[]`) names the gates whose run, beside a held build
  lock, builds on a private copy of the build (`coding-loop/FR-450`).
  `land: [intake:]` (default `nil`) is the prefix under which a branch pushed
  to the mirror joins the host's train (`coding-loop/FR-599`); a raise lane
  is handed there (`platform/FR-317`). `land: [auto:]` (default true) is
  whether the watch starts the lander for a queued entry no one lands
  (`coding-loop/FR-598`).
  `heal_diverged:` (default true) is whether the watch rebuilds a diverged
  base's runner commits on the upstream (`coding-loop/FR-881`); false keeps
  the local base and the orchestrator's item.
  `agent_share: [window_s:, foreign_share:, loops_reserved:]` (defaults 7200,
  0.25 and 0.10) are the window of the health pass's agent share check, the
  share at which a foreign workload is alerted and the share the loops keep
  (`coding-loop/FR-1955`).

  `cost_window:` (default 10), `cost_ceiling:` (tokens per converged task,
  no default) and `park_ceiling:` (default 0.3) hold a stream that spends
  without converging (`coding-loop/FR-031`).

  `budget: [weights:]` sets the weight of each token class of a model call
  (`coding-loop/FR-453`): `input:` (default 1.0), `cache_creation:` (1.25),
  `cache_read:` (0.1) and `output:` (5.0), the price shares; all four at 1.0
  sum raw tokens. A call's weighted tokens are the sum of its counts times
  these weights. `session_spend:` (default 18, `nil` turns it off) halts a
  turn once its session's calls weigh that many times `session_tokens`
  weighted tokens (`coding-loop/FR-285`): 3960000 at `session_tokens: 220000`,
  so a 200-call session at the measured p90 rate of about 10500 weighted
  tokens per call (about 2.1M) passes and a runaway halts near 400 calls. The
  per-call context wall at `session_tokens` is unweighted. A turn that halts
  there or at the spend with no closing note continues in a fresh session
  while its session moved the tree, up to `repairs:` times
  (`coding-loop/FR-377`). `change_spend:` (default 72, `nil` turns it off)
  holds a change whose turns weighed more than that many times
  `session_tokens` weighted tokens since its last closed task
  (`coding-loop/FR-282`): 15840000 at 220000, four session walls, one task's
  autonomous allowance of three sessions plus one answered session.

  `idle_rounds:` (default `nil`, derived; `false` turns it off) is the round
  cap of a coder turn (`coding-loop/FR-1650`): a turn that passes that many
  model rounds without an edit or a commit is told to reach a stable point,
  halts 10 rounds later, and the task continues in a fresh session from its
  note. The derived cap is the soft share of `session_tokens` over 8000 (22
  at 220000 and 0.8): a reading round adds about 2000 tokens of context, so
  the cap ends a reading run once it grew the context by a quarter of the
  soft share, about twice the 20k to 26k base a fresh session starts from.

  `batch_rule:` (default `:affinity`, or `:overlap`) and `batch_affinity:`
  (default 0.2, above 0 and at most 1) are the join test of a coder
  session's batch (`coding-loop/FR-347`). `line_affinity:` (default 0.5,
  above 0 and at most 1) is the Jaccard index of two changes' app sets at
  which the watch puts them in one line (`coding-loop/FR-349`).
  `batch_rotate:` (default `false`) alternates coder sessions between two
  arms: `true` one-task and configured sessions (`coding-loop/FR-254`),
  `:rule` sessions under `batch_rule: :overlap` and `:affinity`
  (`coding-loop/FR-350`).

  `turn_waits:` (default `:deny`, or `:allow`) puts the turn-waits hook in
  the coder's settings layer and leaves Monitor out of its tools
  (`coding-loop/FR-481`); `:allow` leaves the hook out and gives Monitor back.

  `standing:` names the decisions the owner leaves to the loop
  (`coding-loop/FR-469`, `coding-loop/FR-470`): `overflow:` (`:ask` or
  `:split`), `base_moved:` (`:ask` or `:merge`), `reserve:` (default
  `[:critical]`, the blast radii that keep every ask) and `split_depth:`
  (default 2).

  `skills:` names each role's skill (`coding-loop/FR-144`): `code:`
  (default `openspec-apply-change`) and `review:` (default
  `lagrange-reviewer`, from the gatehouse-openspec plugin).

  `config_dir:` (default `nil`, read as `~/.claude` of the user the loop
  runs as) is the agent CLI's configuration directory of the default
  account, the one a host profile with no `accounts:` runs on: its turns
  run with `CLAUDE_CONFIG_DIR` set to it, or unset when it is `nil` so the
  CLI reads its own default, never the starting process's value, and its
  limit holds and the loop's skill lookup read it
  (`coding-loop/FR-471`).
  """
  @moduledoc tier: :extension

  @behaviour Gatehouse.Config.Section

  @radii [:contained, :coupled, :critical]
  @roles [:coder, :planner, :reviewer, :fallback, :mechanical]

  @defaults [
    gate: "precommit",
    finish_gate: "prepush",
    repairs: 2,
    forbidden_env: [],
    tools: [],
    lanes: nil,
    load_per_core: 2.0,
    plan: nil,
    budget: [],
    tier: :delegated_cli,
    models: [coder: "opus", fallback: "sonnet"],
    skills: [code: "openspec-apply-change", review: "lagrange-reviewer"],
    batch_tasks: 6,
    batch_rotate: false,
    batch_rule: :affinity,
    batch_affinity: 0.2,
    session_tokens: 220_000,
    soft_share: 0.8,
    pack_bytes: 6000,
    interval: 60,
    plan_approval: :auto,
    turn_waits: :deny,
    task_share: 0.25,
    line_tasks: 12,
    line_affinity: 0.5,
    finish: [],
    migration_paths: ["priv/repo/migrations", "priv/resource_snapshots"],
    followups_max: 10,
    on_wait: nil,
    limit_wait: 1800,
    session_resumes: 3,
    resume_margin_seconds: 120,
    review_rounds: 2,
    finish_repairs: 1,
    push: nil,
    scr_daily: 3,
    worktree_ttl_days: 3,
    claim_lapse_hours: 6,
    slot_wait_minutes: 30,
    delivery_begin_minutes: 15,
    delivery_wall_minutes: 180,
    silent_stop_after: nil,
    cost_window: 10,
    stale_after: 300,
    cost_ceiling: nil,
    park_ceiling: 0.3,
    change_spend: 72,
    session_spend: 18,
    idle_rounds: nil,
    staging: [],
    health: [],
    orchestrator: [],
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
    agent_share: []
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
    failed_retries: 1,
    failed_retry_hours: 6,
    idle_use: 0.5,
    parked_minutes: 30
  ]
  @land [auto: true, intake: nil]
  @orchestrator [brief_bytes: 8192, presence_minutes: 30, handoff: []]
  @handoff [on_compaction: true, context_tokens: 250_000, landings: 5]
  @standing [overflow: :ask, base_moved: :ask, reserve: [:critical], split_depth: 2]

  @skills [
    code: "openspec-apply-change",
    plan: "openspec-propose",
    replan: "openspec-update-change",
    review: "lagrange-reviewer"
  ]

  @impl true
  def key, do: :loop

  @impl true
  def lane_claim(root, change, branch) do
    case Lagrange.Loop.Claims.claim(root, change, branch) do
      :ok ->
        :ok

      {:taken, holder} ->
        {:error, "#{change} is claimed by #{holder}"}

      {:conflict, conflict} ->
        {:error, "#{change} is not claimed: " <> Lagrange.Loop.Claims.refusal(conflict)}

      :error ->
        {:error, "no claim taken: remote did not answer"}
    end
  end

  @impl true
  def validate(section) do
    section = Keyword.validate!(section, @defaults)
    models = models!(Keyword.fetch!(section, :models))
    budget!(section[:session_tokens], models)

    section
    |> Keyword.put(:models, models)
    |> Keyword.put(:lanes, lanes!(section[:lanes]))
    |> Keyword.put(:load_per_core, load_per_core!(section[:load_per_core]))
    |> Keyword.update!(:budget, &budget_setting!/1)
    |> Keyword.update!(:skills, &Keyword.merge(@skills, &1))
    |> Keyword.update!(:finish, &Keyword.merge([shape: [], critical: []], &1))
    |> Keyword.update!(:staging, &staging!/1)
    |> Keyword.update!(:health, &health!/1)
    |> Keyword.update!(:orchestrator, &orchestrator!/1)
    |> Keyword.update!(:archive, &archive!/1)
    |> Keyword.update!(:standing, &standing!/1)
    |> Keyword.update!(:prepare, &prepare!/1)
    |> Keyword.update!(:after_landing, &after_landing!/1)
    |> Keyword.update!(:code_paths, &code_paths!/1)
    |> Keyword.update!(:config_dir, &config_dir!/1)
    |> Keyword.update!(:read_only, &read_only!/1)
    |> Keyword.update!(:land, &land!/1)
    |> Keyword.update!(:agent_share, &agent_share!/1)
    |> plan_approval!()
    |> turn_waits!()
    |> worktree_ttl!()
    |> batching!()
    |> idle_rounds!()
    |> silent_stop_after!()
  end

  @doc """
  The round cap of a coder turn under `config` (`coding-loop/FR-1650`): the
  `idle_rounds:` setting, its derived default when `nil`, `nil` when `false`.
  """
  @spec idle_rounds(keyword()) :: pos_integer() | nil
  def idle_rounds(config) do
    case config[:idle_rounds] do
      false -> nil
      n when is_integer(n) -> n
      nil -> derived_rounds(config[:session_tokens], config[:soft_share])
    end
  end

  defp derived_rounds(tokens, share) when is_integer(tokens) and is_number(share),
    do: max(div(round(tokens * share), 8000), 1)

  defp derived_rounds(_tokens, _share), do: nil

  defp idle_rounds!(section) do
    case section[:idle_rounds] do
      n when is_nil(n) or n == false or (is_integer(n) and n > 0) ->
        section

      other ->
        raise ArgumentError,
              "loop: [idle_rounds: #{inspect(other)}] is neither a positive integer, nil nor false"
    end
  end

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

  defp code_paths!(paths) do
    if is_list(paths) and Enum.all?(paths, &is_binary/1),
      do: paths,
      else:
        raise(
          ArgumentError,
          "loop: [code_paths: #{inspect(paths)}] is not a list of path globs"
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
    :failed_retry_hours
  ]

  defp health!(section) do
    section = Keyword.validate!(section, @health)

    use = section[:idle_use]

    if not (is_number(use) and use >= 0 and use <= 1) do
      raise ArgumentError,
            "loop: [health: [idle_use: #{inspect(use)}]] is not a share from 0 to 1"
    end

    for {key, value} <- Keyword.delete(section, :idle_use),
        not (is_integer(value) and value >= 0),
        value != nil or key in @no_nil do
      raise ArgumentError,
            "loop: [health: [#{key}: #{inspect(value)}]] is not a whole number >= 0"
    end

    section
  end

  # `orchestrator:` (`coding-loop/FR-196`): the byte cap of the brief's body
  # and the minutes within which an act names its person on the presence line.
  # `handoff:` (`coding-loop/FR-198`) holds the three hand-off triggers, each
  # `nil` for off: `on_compaction:` a boolean, `context_tokens:` and
  # `landings:` positive whole numbers.
  defp orchestrator!(section) do
    section = Keyword.validate!(section, @orchestrator)

    for {key, value} <- section, key != :handoff, not (is_integer(value) and value > 0) do
      raise ArgumentError,
            "loop: [orchestrator: [#{key}: #{inspect(value)}]] is not a positive whole number"
    end

    Keyword.update!(section, :handoff, &handoff!/1)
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

  @doc "The validated `loop:` section of `.gatehouse.exs` under `root`, defaults filled in."
  @spec load(Path.t()) :: keyword()
  def load(root) do
    case Gatehouse.Config.get(:loop, nil, root) do
      nil -> validate([])
      section -> section
    end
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

  # `land:` (`coding-loop/FR-598`, `coding-loop/FR-599`).
  defp land!(section) do
    section = Keyword.validate!(section, @land)

    cond do
      not is_boolean(section[:auto]) ->
        raise ArgumentError, "loop: [land: [auto: #{inspect(section[:auto])}]] is not a boolean"

      not (is_nil(section[:intake]) or (is_binary(section[:intake]) and section[:intake] != "")) ->
        raise ArgumentError,
              "loop: [land: [intake:]] is a branch prefix or nil: #{inspect(section[:intake])}"

      true ->
        section
    end
  end

  defp config_dir!(nil), do: nil
  defp config_dir!(dir) when is_binary(dir) and dir != "", do: Path.expand(dir)

  defp config_dir!(other),
    do:
      raise(
        ArgumentError,
        "loop: [config_dir:] is the agent CLI's configuration directory of the default account, a path or nil: #{inspect(other)}"
      )

  @doc "The model entry of `role` for a change of blast radius `radius`."
  @spec model(keyword(), atom(), atom()) :: keyword()
  def model(config, role, radius), do: config |> Keyword.fetch!(:models) |> get_in([role, radius])

  @doc "Whether `name` is a model some role of `config` runs on."
  @spec named_model?(keyword(), String.t()) :: boolean()
  def named_model?(config, name) do
    Enum.any?(config[:models], fn {_role, by_radius} ->
      Enum.any?(by_radius, fn {_radius, entry} -> entry[:model] == name end)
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

    planner = if models[:planner], do: per_radius!(:planner, models[:planner]), else: coder
    reviewer = if models[:reviewer], do: per_radius!(:reviewer, models[:reviewer]), else: fallback
    mechanical = per_radius!(:mechanical, models[:mechanical] || "sonnet")

    resolved = [
      coder: coder,
      planner: planner,
      reviewer: reviewer,
      fallback: fallback,
      mechanical: mechanical
    ]

    Enum.each(@radii, &independent!(resolved, &1))
    resolved
  end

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

  defp entry!(_role, name) when is_binary(name), do: entry!(nil, model: name)

  defp entry!(role, entry) when is_list(entry) do
    unless is_binary(entry[:model]),
      do: raise(ArgumentError, "loop: [models: [#{role}:]] names no model: #{inspect(entry)}")

    Keyword.merge([effort: nil, window: 1_000_000, max_output: 64_000], entry)
  end

  defp entry!(role, other),
    do: raise(ArgumentError, "loop: [models: [#{role}:]] is not a model entry: #{inspect(other)}")

  defp independent!(models, radius) do
    for {role, checked} <- [reviewer: :coder, fallback: :coder, reviewer: :planner],
        model = get_in(models, [role, radius, :model]),
        model == get_in(models, [checked, radius, :model]) do
      raise ArgumentError,
            "loop: [models: [#{role}:]] and [models: [#{checked}:]] both run on #{model} for the radius #{radius}; " <>
              "the #{role} must run on another model than the role it checks"
    end
  end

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
    budget = Keyword.validate!(budget, weekly_tokens: nil, reserve: nil, weights: [])
    Keyword.update!(budget, :weights, &Lagrange.Loop.Weights.validate!/1)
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
