defmodule Lagrange.Loop.Stand.Catalog do
  @moduledoc """
  The stand's edge-case scenarios (`coding-loop/FR-2189`): each runs one
  approved change through the world with the scripted agent, the liveness
  check after every tick, and ends in the state and reason it declares.
  A scenario whose fix is an open change names it in `open:`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Stand.{Failure, Fixture, Live, World}

  @limit "You've hit your limit · resets 3pm (UTC)"
  @partial %{
    "partial" => true,
    "done" => "half of the task",
    "fragile" => "nothing",
    "next" => "the other half"
  }
  @ask %{
    "partial" => true,
    "done" => "nothing",
    "fragile" => "nothing",
    "next" => "nothing",
    "blocked" => "which of the two formats the person wants"
  }
  @code %{"lib/c.ex" => "defmodule C do\nend\n"}

  @doc "Every scenario: `%{name, script, world, ticks, expect: {outcome, reason}, open}`."
  def all do
    [
      scenario("limit_refused", [%{refused: @limit}], expect: {:waiting, "limit_refused"}),
      scenario("empty_resumed_turn", [%{note: @partial}, %{calls: [], note: :none}],
        expect: {:converged, nil},
        open: "call-an-empty-resumed-turn-a-harness-fault"
      ),
      scenario("cli_exit", [%{exit: 1}, %{exit: 1}], expect: {:waiting, "harness"}),
      scenario("silent_session", [%{note: @partial}, %{silent: 30}],
        expect: {:waiting, "silent"},
        open: "end-a-dead-or-silent-loop-run-and-free-its-slot"
      ),
      scenario("malformed_note", [%{note: :malformed}], expect: {:stalled, "moved no line"}),
      scenario("red_then_green", [%{write: %{"lib/c.ex" => "RED\n"}}, %{write: @code}],
        expect: {:converged, nil}
      ),
      scenario("main_moves", [%{write: @code, fault: :move_main}], expect: {:converged, nil}),
      scenario("two_unknown_reviews", [%{write: @code}],
        world: [review: ["unknown", "unknown"]],
        expect: {:converged, nil}
      ),
      scenario("disk_floor", [%{write: @code}],
        world: [gate: {:disk, 2}],
        expect: {:waiting, "disk"}
      ),
      scenario("db_restart", [%{fault: :db_restart}],
        expect: {:converged, nil},
        open: "restart-a-loop-that-crashed-on-the-platform"
      ),
      scenario("mirror_push_refused", [%{write: @code}],
        world: [at: [{1, :refuse_push}]],
        expect: {:converged, nil}
      ),
      scenario("unanswered_ask", [%{note: @ask}], expect: {:waiting, "formats"})
    ]
  end

  defp scenario(name, script, opts) do
    %{
      name: name,
      script: script,
      world: Keyword.get(opts, :world, []),
      ticks: Keyword.get(opts, :ticks, 6),
      expect: Keyword.fetch!(opts, :expect),
      open: opts[:open]
    }
  end

  @doc "The scenario named `name`, or `nil`."
  def fetch(name), do: Enum.find(all(), &(&1.name == name))

  @doc """
  Runs `scenario` in `dir`: `%{name, result, ticks, spent, ending, failure}`,
  `result` `:pass` when every tick held the liveness check and the run
  ended as declared, else `:fail` with `failure` naming why.
  """
  def run(scenario, dir, opts \\ []) do
    changes = %{"c" => Fixture.planned("status: approved\n", %{spec: nil})}
    {live, opts} = Keyword.pop(opts, :live)
    live = live && Keyword.put_new_lazy(live, :spend, &Live.spend/0)

    world =
      [script: %{"c" => scenario.script}, once: true, stall_ticks: 3, live: live]
      |> Keyword.merge(scenario.world)
      |> Keyword.merge(opts)
      |> coder_model(live[:model], live[:config_dir])

    w = World.new(dir, changes, world)

    {result, w} =
      try do
        World.steps(w, scenario.ticks)
      rescue
        e in Failure -> {report(scenario, w, nil, e.message), w}
      else
        w ->
          ending = ending(w)

          failure =
            if not ended?(ending, scenario.expect),
              do: "ended #{show(ending)}, expected #{show(scenario.expect)}"

          {report(scenario, w, ending, failure), w}
      end

    World.stop(w)
    result |> halted(live) |> recorded(w)
  end

  # A live run's coder runs on its one `model` (the fallback, which must
  # differ, on the next cheapest) and signs in from its `config_dir`.
  defp coder_model(world, nil, _config_dir), do: world

  defp coder_model(world, model, config_dir) do
    models = ~s(models: [coder: "#{model}", fallback: "#{fallback(model)}"])
    dir = if config_dir, do: [~s(config_dir: #{inspect(config_dir)})], else: []
    Keyword.update(world, :config, [models | dir], &(List.wrap(&1) ++ [models | dir]))
  end

  @doc "The fallback model of a live run whose coder runs on `model`."
  def fallback("haiku"), do: "sonnet"
  def fallback(_model), do: "haiku"

  defp report(scenario, w, ending, failure) do
    %{
      name: scenario.name,
      result: if(failure, do: :fail, else: :pass),
      ticks: if(ending, do: w.tick),
      spent: if(ending, do: World.spent(w), else: 0),
      ending: ending,
      failure: failure,
      open: scenario.open,
      usd: nil
    }
  end

  # A live run reports its dollars, and `budget` or `unpriced` when its spend halted it.
  defp halted(result, nil), do: result

  defp halted(result, live) do
    case Live.spent(live[:spend]) do
      {usd, nil} ->
        %{result | usd: usd}

      {usd, why} ->
        %{result | usd: usd, result: why, failure: "#{why}: spent #{usd} of #{live[:budget]} USD"}
    end
  end

  # Each loop of the run gets a `stand` event, the source of its score (`coding-loop/FR-2191`).
  defp recorded(result, w) do
    for loop <- World.loops(w.root) do
      Ash.create!(
        Lagrange.Loop.Store.Event,
        %{
          loop_id: loop.id,
          repo_root: w.root,
          kind: "stand",
          data: %{"scenario" => result.name, "failure" => result.failure}
        },
        action: :record
      )
    end

    result
  end

  @doc "The newest loop's outcome and, unless it converged, the reason its run waits or ended."
  def ending(w) do
    case World.loops(w.root) do
      [] ->
        {:none, nil}

      [loop | _] ->
        outcome = loop.outcome || :running
        runs = World.task_runs(w.root) |> Enum.filter(&(&1.loop_id == loop.id))

        reason =
          case Enum.find(runs, &(&1.state == :waiting)) do
            _ when outcome == :converged -> nil
            nil -> runs |> Enum.map(& &1.ask) |> Enum.reject(&is_nil/1) |> List.last()
            run -> with {reason, owner} <- World.parked(run), do: "#{reason} (#{owner})"
          end

        {outcome, reason}
    end
  end

  defp ended?({outcome, nil}, {outcome, nil}), do: true

  defp ended?({outcome, reason}, {outcome, want}) when is_binary(reason) and is_binary(want),
    do: reason =~ want

  defp ended?(_ending, _expect), do: false

  defp show({outcome, nil}), do: "#{outcome}"
  defp show({outcome, reason}), do: "#{outcome} (#{reason})"
end
