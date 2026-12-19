defmodule Gatehouse.Gates.Cheap do
  @moduledoc """
  The cheap stage of a prepush (`testing/FR-1309`): the steps its recorded
  `gate_step` events measure as cheap (`Gatehouse.Catches.cheap/3`) under
  `GATEHOUSE_CHEAP_STEP_SECONDS`, 60 when unset, named in one line before
  the first step starts.
  """

  alias Gatehouse.{Catches, Config, Events, Step}

  @threshold_env "GATEHOUSE_CHEAP_STEP_SECONDS"
  @threshold 60
  @stop_env "GATEHOUSE_CHEAP_STOP"

  @doc "The names of `steps` in the cheap stage of `gate`: a prepush's measured cheap steps, said in one line, every step of a precommit under `GATEHOUSE_PRECOMMIT_FIRST_RED=1`, else none."
  @spec stage(atom(), Path.t(), [Step.t()]) :: [String.t()]
  def stage(:prepush, root, steps) do
    names(steps, Catches.cheap(root, :prepush, threshold()))
  end

  def stage(:precommit, _root, steps) do
    if Config.env("GATEHOUSE_PRECOMMIT_FIRST_RED") == "1",
      do: Enum.map(steps, & &1.name),
      else: []
  end

  def stage(_gate, _root, _steps), do: []

  @doc false
  def plan(:prepush, root, steps) do
    events = Events.read(root)
    measured = Catches.cheap_from(events, :prepush, threshold())
    {names(steps, measured), Catches.priorities(events, :prepush)}
  end

  def plan(gate, root, steps), do: {stage(gate, root, steps), %{}}

  defp names(steps, measured) do
    names = for %Step{name: name} <- steps, MapSet.member?(measured, Events.key(name)), do: name
    Mix.shell().info("cheap stage: " <> if(names == [], do: "none", else: Enum.join(names, ", ")))
    names
  end

  @doc """
  The stage whose first red stops the run (`testing/FR-1308`): none unless
  the run stops at its first red (`testing/FR-1832`), and none under
  `all: true` or `GATEHOUSE_CHEAP_STOP=0`, which run every step.
  """
  @spec stop([String.t()], keyword()) :: [String.t()]
  def stop(stage, opts), do: if(stops?(opts), do: stage, else: [])

  @doc """
  Whether a cheap red stops the run: only under `GATEHOUSE_KEEP_GOING=0`,
  and not under `all: true` or `GATEHOUSE_CHEAP_STOP=0`.
  """
  @spec stops?(keyword()) :: boolean()
  def stops?(opts),
    do:
      opts[:all] != true and env(@stop_env) != "0" and
        not Gatehouse.Reds.keep_going?(env("GATEHOUSE_KEEP_GOING"))

  @doc """
  The seconds under which a failed step needing at most `compile` counts as
  a cheap red whether or not the stage names it (`testing/FR-1321`), or
  `nil` for a gate other than `prepush` and under `all: true` or
  `GATEHOUSE_CHEAP_STOP=0`.
  """
  @spec fast_red(atom(), keyword()) :: number() | nil
  def fast_red(:prepush, opts), do: if(stops?(opts), do: threshold())
  def fast_red(_gate, _opts), do: nil

  @doc "Whether `result` failed within `limit` seconds of its start and needs nothing beyond `compile`."
  @spec fast?(Gatehouse.Result.t(), number() | nil) :: boolean()
  def fast?(%Gatehouse.Result{status: :failed, seconds: seconds, step: step}, limit)
      when is_number(limit),
      do: seconds <= limit and step.needs -- ["compile"] == []

  def fast?(_result, _limit), do: false

  @doc """
  The steps of `stage` that can run before a seat (`testing/FR-1318`): each
  whose prerequisites in `waits` (`%{name => [name]}`, the steps it needs or
  starts after) are all such steps, in `stage` order.
  """
  @spec early([String.t()], %{String.t() => [String.t()]}) :: [String.t()]
  def early(stage, waits), do: grow(MapSet.new(), stage, waits)

  defp grow(early, stage, waits) do
    next =
      for name <- stage,
          Enum.all?(Map.get(waits, name, []), &MapSet.member?(early, &1)),
          into: MapSet.new(),
          do: name

    if next == early,
      do: Enum.filter(stage, &MapSet.member?(early, &1)),
      else: grow(next, stage, waits)
  end

  defp threshold do
    case Float.parse(env(@threshold_env) || "") do
      {seconds, ""} when seconds > 0 -> seconds
      _ -> @threshold
    end
  end

  defp env(name) do
    case Config.override(:cheap_env) do
      nil -> Config.env(name)
      env -> Map.get(env, name)
    end
  end
end
