defmodule Gatehouse.Gates.Cheap do
  @moduledoc """
  The cheap stage of a prepush (`testing/FR-1309`): the steps its recorded
  `gate_step` events measure as cheap (`Gatehouse.Catches.cheap/3`) under
  `GATEHOUSE_CHEAP_STEP_SECONDS`, 60 when unset, named in one line before
  the first step starts.
  """

  alias Gatehouse.{Catches, Events, Step}

  @threshold_env "GATEHOUSE_CHEAP_STEP_SECONDS"
  @threshold 60

  @doc "The names of `steps` in the cheap stage of `gate`, said in one line; none but for a prepush."
  @spec stage(atom(), Path.t(), [Step.t()]) :: [String.t()]
  def stage(:prepush, root, steps) do
    measured = Catches.cheap(root, :prepush, threshold())
    names = for %Step{name: name} <- steps, MapSet.member?(measured, Events.key(name)), do: name
    Mix.shell().info("cheap stage: " <> if(names == [], do: "none", else: Enum.join(names, ", ")))
    names
  end

  def stage(_gate, _root, _steps), do: []

  defp threshold do
    case Float.parse(System.get_env(@threshold_env, "")) do
      {seconds, ""} when seconds > 0 -> seconds
      _ -> @threshold
    end
  end
end
