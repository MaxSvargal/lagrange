defmodule Lagrange.Loop.Turn do
  @moduledoc """
  A loop turn kind as one declaration (`coding-loop/FR-2179`). A kind is a
  module that declares the entry its turn launches on, the tools its
  session may call, its prompt, the JSON schema of its answer, the findings
  the runner derives from that answer and the step each outcome leads to.
  `run/4` launches every model turn from such a declaration and holds what
  every kind shares: the session's context, spend and idle-round walls, the
  soft share, the account slot and the launch window of
  `coding-loop/FR-1876`. `Lagrange.Loop.Turn.Registry` lists the kinds.

  `use Lagrange.Loop.Turn` declares a coder-like kind: the coder's system
  prompt, settings, tools, scout and closing-note schema, no findings of its
  own and the step `:tick` on every outcome; a kind overrides what differs.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Config, LaunchWindow, Prompt, RolePrompt, Weights}
  alias Lagrange.Loop.Turn.Subjects

  @typedoc """
  The entry a turn launches on: a model role of `coding-loop/FR-022`, a tier
  of `coding-loop/FR-2157`, `:session` for the entry of the session the turn
  runs in (the task's tier entry the runner chose), or `:runner` for a turn
  that starts no agent CLI.
  """
  @type entry :: atom()

  @typedoc "What a turn ended with, as `Lagrange.Loop.Runner` classifies it."
  @type outcome :: :pass | :findings | :blocked | :overflow | :stop

  @typedoc "The step that follows an outcome."
  @type step :: :tick | {:turn, atom()} | {:park, String.t()} | :escalate | :hand_back

  @doc "The kind's name, as `turn` events record it under `kind`."
  @callback name() :: atom()
  @doc "The entry the turn launches on, from the task and the turn's context."
  @callback entry(task :: map(), ctx :: map()) :: entry()
  @doc "The tools the session may call, as the agent CLI's allowed list."
  @callback tools(ctx :: map()) :: String.t() | nil
  @doc "The prompt, from the task and the kind's own inputs."
  @callback prompt(task :: map(), args :: map()) :: String.t()
  @doc "The JSON schema of the turn's answer."
  @callback schema() :: map() | nil
  @doc "The findings the runner derives from the turn's answer."
  @callback check(answer :: term(), ctx :: map()) :: [map()]
  @doc "The step that follows `outcome`."
  @callback next(outcome(), ctx :: map()) :: step()
  @doc "The session's system prompt."
  @callback system(ctx :: map()) :: String.t()
  @doc "The session's settings layer."
  @callback settings(ctx :: map()) :: String.t()
  @doc "The subagents the session may start, as `--agents` JSON, or nil."
  @callback agents(ctx :: map()) :: String.t() | nil
  @doc "The launch kind the account window gate checks, or nil for the task's."
  @callback launch_kind() :: atom() | nil
  @doc "Whether the idle-round wall of `coding-loop/FR-1650` holds for the kind."
  @callback idle_rounds?() :: boolean()

  @doc """
  The subjects the turn must answer, each checked by
  `Lagrange.Loop.Turn.Subjects` (`coding-loop/FR-2182`); none when the kind
  does not declare it.
  """
  @callback subjects(task :: map(), ctx :: map()) :: [Lagrange.Loop.Turn.Subjects.subject()]

  @optional_callbacks system: 1,
                      settings: 1,
                      agents: 1,
                      launch_kind: 0,
                      idle_rounds?: 0,
                      subjects: 2

  @callbacks [name: 0, entry: 2, tools: 1, prompt: 2, schema: 0, check: 2, next: 2]

  @idle_grace 10

  @roles [:coder, :planner, :reviewer, :fallback, :standard_reviewer, :light_reviewer]

  defmacro __using__(_opts) do
    quote do
      @behaviour Lagrange.Loop.Turn

      @impl true
      def entry(_task, _ctx), do: :session

      @impl true
      def tools(ctx), do: Lagrange.Loop.Turn.coder_tools(ctx)

      @impl true
      def schema, do: Lagrange.Loop.Prompt.note_schema()

      @impl true
      def check(_answer, _ctx), do: []

      @impl true
      def next(_outcome, _ctx), do: :tick

      @impl true
      def system(ctx), do: Lagrange.Loop.Turn.coder_system(ctx)

      @impl true
      def settings(ctx), do: Lagrange.Loop.Turn.coder_settings(ctx)

      @impl true
      def agents(ctx), do: Lagrange.Loop.Turn.coder_agents(ctx)

      @impl true
      def launch_kind, do: nil

      @impl true
      def idle_rounds?, do: true

      defoverridable entry: 2,
                     tools: 1,
                     schema: 0,
                     check: 2,
                     next: 2,
                     system: 1,
                     settings: 1,
                     agents: 1,
                     launch_kind: 0,
                     idle_rounds?: 0
    end
  end

  @doc "Whether `module` implements the behaviour's required callbacks."
  @spec implements?(module()) :: boolean()
  def implements?(module) do
    Code.ensure_loaded?(module) and
      Enum.all?(@callbacks, fn {name, arity} -> function_exported?(module, name, arity) end)
  end

  @doc "The coder's tools under the loop's `turn_waits:` and scout settings."
  @spec coder_tools(map()) :: String.t()
  def coder_tools(%{config: config}),
    do: RolePrompt.tools(:coder, config[:turn_waits], Config.scout(config) != nil)

  @doc "The coder's system prompt under the loop's `coder_rules:` and scout."
  @spec coder_system(map()) :: String.t()
  def coder_system(%{config: config}),
    do: Prompt.system(config[:coder_rules] || [], Config.scout(config) != nil)

  @doc """
  The coder's settings layer, with the product's own `.claude/settings.json`
  of the seat's worktree for the keys a product may override
  (`coding-loop/FR-1897`).
  """
  @spec coder_settings(map()) :: String.t()
  def coder_settings(%{config: config} = seat) do
    Prompt.coder_settings(
      config[:turn_waits],
      config[:bash_output_chars],
      Config.scout(config) != nil,
      product_settings(Map.get(seat, :worktree))
    )
  end

  defp product_settings(nil), do: %{}

  defp product_settings(worktree) do
    with {:ok, body} <- File.read(Path.join([worktree, ".claude", "settings.json"])),
         {:ok, %{} = settings} <- JSON.decode(body) do
      settings
    else
      _ -> %{}
    end
  end

  @doc "The scout subagent of `coding-loop/FR-2160`, when the loop names one."
  @spec coder_agents(map()) :: String.t() | nil
  def coder_agents(%{config: config}) do
    scout = Config.scout(config)
    scout && Prompt.scout_agents(scout)
  end

  @doc """
  The entry `kind` launches on in `seat`: the session's entry for
  `:session`, else the model of the declared role or tier for the change's
  radius.
  """
  @spec entry(module(), map(), map()) :: keyword()
  def entry(kind, seat, task) do
    case kind.entry(task, seat) do
      :session -> seat.session_entry
      :runner -> :runner
      role when role in @roles -> Config.model(seat.config, role, seat.radius)
      tier -> Config.tier(seat.config, tier, seat.radius)
    end
  end

  @doc """
  Runs one turn of `kind` in `seat` with `a`'s prompt and resume, for
  `task`. `seat` holds `:config`, `:worktree`, `:radius`, `:session_entry`
  (the entry of the session the turn runs in), `:spent` (the session's
  spend so far), `:soft` (the soft-share file, or nil), `:launch_id`,
  `:task_kind` (the launch kind of the task, a function of no arguments),
  `:on_event` and `:account`, a function of the request and the launch that
  runs it through `Lagrange.Loop.Accounts`. The result's turn carries the
  wall that halted it as `halt`, `idle_capped`, the entry as `entry` and the
  kind's name as `kind`.
  """
  @spec run(module(), map(), map(), map()) :: {:ok, map()} | {:error, term()}
  def run(kind, seat, a, task) do
    entry = entry(kind, seat, task)
    config = seat.config
    budget = config[:session_tokens]
    soft = round(budget * config[:soft_share])
    soft_file = seat[:soft]
    total = session_total(config)
    # Slot 1 holds the session's spend, slot 2 the wall that halted the turn (1 budget, 2 total,
    # 3 rounds), slot 3 the rounds since the last edit or commit, slot 4 whether they reached the
    # round cap (`coding-loop/FR-1650`).
    spent = :counters.new(4, [])
    :counters.put(spent, 1, if(a.resume, do: seat[:spent] || 0, else: 0))
    weights = Weights.from(config)
    cap = if kind.idle_rounds?(), do: Config.idle_rounds(config)
    # The call keys counted so far (`coding-loop/FR-376`), the identity `Stream.calls/1` folds by,
    # each with the output counted for it: a call's input classes count once and its output by
    # the increase its later events report (design D5).
    seen = :ets.new(:turn_calls, [:set, :public])
    on_call = on_call(spent, seen, weights, {budget, total, cap, soft, soft_file})

    subjects = subjects(kind, task, seat)

    request = %{
      prompt:
        if(subjects == [], do: a.prompt, else: a.prompt <> "\n\n" <> Subjects.prompt(subjects)),
      system: kind.system(seat),
      settings: kind.settings(seat),
      cwd: seat.worktree,
      model: entry,
      resume: a.resume,
      schema: if(subjects == [], do: kind.schema(), else: Subjects.schema(kind.schema())),
      tools: kind.tools(seat),
      agents: kind.agents(seat),
      env: env(soft_file, config),
      on_call: on_call,
      on_event: seat[:on_event] || fn _event -> :ok end
    }

    launch = %{
      id: seat.launch_id,
      brief: %{
        tokens: budget,
        model: entry[:model],
        kind: kind.launch_kind() || seat.task_kind.()
      }
    }

    try do
      case seat.account.(request, launch) do
        {:ok, turn} ->
          wall = Enum.at([nil, :budget, :total, :rounds], :counters.get(spent, 2))

          turn =
            Map.merge(turn, %{
              halt: wall,
              idle_capped: :counters.get(spent, 4) == 1,
              entry: entry,
              kind: kind.name()
            })

          {:ok, answered(turn, kind, subjects, seat)}

        other ->
          other
      end
    after
      :ets.delete(seen)
    end
  end

  defp subjects(kind, task, seat) do
    if function_exported?(kind, :subjects, 2), do: kind.subjects(task, seat), else: []
  end

  # The subject check of `coding-loop/FR-2182`, before the kind's own `check/2`: the findings the
  # answers leave, a `pass` with one turned to `block`, each extra answer recorded and ignored.
  defp answered(turn, _kind, [], _seat), do: turn

  defp answered(turn, kind, subjects, seat) do
    answers = List.wrap(is_map(turn[:note]) && turn.note["answers"])
    {findings, extra} = Subjects.check(subjects, answers, seat.worktree)
    record = seat[:record] || fn _kind, _data -> :ok end

    for a <- extra,
        do: record.("extra_answer", %{"subject" => a["subject"], "answer" => a["answer"]})

    note = Subjects.verdict(turn[:note], findings)

    Map.merge(turn, %{
      note: note,
      findings: findings ++ kind.check(note, seat),
      subjects: %{subjects: subjects, answers: answers, findings: findings, extra: extra}
    })
  end

  @doc "The launch kind of `task` for the account window gate."
  @spec task_kind(map()) :: atom()
  def task_kind(task), do: LaunchWindow.kind(task)

  defp env(nil, _config), do: []

  defp env(soft_file, config) do
    scout = Config.scout(config)

    [{"LAGRANGE_LOOP_SOFT", soft_file}] ++
      if(scout, do: [{"CLAUDE_CODE_SUBAGENT_MODEL", scout}], else: [])
  end

  defp on_call(spent, seen, weights, {budget, total, cap, soft, soft_file}) do
    fn
      context, %{key: key} = call ->
        new? = :ets.member(seen, key) == false
        :counters.add(spent, 1, counted(seen, key, call, weights))
        rounds = idle_round(spent, new?, call)
        wall(spent, context, rounds, {budget, total, cap, soft, soft_file})

      context, _id ->
        wall(spent, context, 0, {budget, total, nil, soft, soft_file})
    end
  end

  defp wall(spent, context, rounds, {budget, total, cap, soft, soft_file}) do
    cond do
      context >= budget ->
        :counters.put(spent, 2, 1)
        :halt

      total && :counters.get(spent, 1) >= total ->
        :counters.put(spent, 2, 2)
        :halt

      cap && rounds >= cap + @idle_grace ->
        :counters.put(spent, 2, 3)
        :halt

      cap && rounds >= cap ->
        :counters.put(spent, 4, 1)
        soft!(soft_file, Prompt.soft_output(Prompt.rounds_message(cap)))
        :cont

      context >= soft ->
        soft!(soft_file, Prompt.soft_output())
        :cont

      true ->
        :cont
    end
  end

  defp soft!(nil, _text), do: :ok
  defp soft!(file, text), do: unless(File.exists?(file), do: File.write!(file, text))

  # The weighted tokens one event adds to the session's spend (`coding-loop/FR-453`).
  defp counted(seen, key, call, weights) do
    case :ets.lookup(seen, key) do
      [] ->
        :ets.insert(seen, {key, call.output})
        Weights.weigh(call, weights)

      [{_, prior}] when call.output > prior ->
        :ets.insert(seen, {key, call.output})
        Weights.weigh(%{output: call.output - prior}, weights)

      _ ->
        0
    end
  end

  # The model rounds since the turn's last edit or commit (`coding-loop/FR-1650`): a new call
  # counts one, an event whose tool calls edit or commit sets it back to 0.
  defp idle_round(spent, new?, call) do
    cond do
      call[:progress] -> :counters.put(spent, 3, 0)
      new? -> :counters.add(spent, 3, 1)
      true -> :ok
    end

    :counters.get(spent, 3)
  end

  @doc "The session spend wall of `coding-loop/FR-285`, or nil."
  @spec session_total(keyword()) :: non_neg_integer() | nil
  def session_total(config) do
    if n = config[:session_spend], do: round(n * config[:session_tokens])
  end
end
