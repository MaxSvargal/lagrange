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

  @doc "The names of `steps` in the cheap stage of `gate`, said in one line; none but for a prepush."
  @spec stage(atom(), Path.t(), [Step.t()]) :: [String.t()]
  def stage(:prepush, root, steps) do
    measured = Catches.cheap(root, :prepush, threshold())
    names = for %Step{name: name} <- steps, MapSet.member?(measured, Events.key(name)), do: name
    Mix.shell().info("cheap stage: " <> if(names == [], do: "none", else: Enum.join(names, ", ")))
    names
  end

  def stage(_gate, _root, _steps), do: []

  @doc """
  The stage whose first red stops the run (`testing/FR-1308`): none under
  `all: true` or `GATEHOUSE_CHEAP_STOP=0`, which run every step.
  """
  @spec stop([String.t()], keyword()) :: [String.t()]
  def stop(stage, opts) do
    if opts[:all] == true or env(@stop_env) == "0", do: [], else: stage
  end

  defp threshold do
    case Float.parse(env(@threshold_env) || "") do
      {seconds, ""} when seconds > 0 -> seconds
      _ -> @threshold
    end
  end

  # The OS setting `name`, or its value in the `:cheap_env` seam a test sets,
  # a map in which a missing name reads unset.
  defp env(name) do
    case Config.override(:cheap_env) do
      nil -> System.get_env(name)
      env -> Map.get(env, name)
    end
  end
end
