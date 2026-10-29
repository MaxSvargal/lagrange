defmodule Lagrange.Engine.Flow.StepRegister do
  @moduledoc """
  A product's register of every step name each of its flows has held
  (`agents/FR-544`): `priv/flow_steps.register`, one `Flow.Module step` row
  per name. Rows only join; a registered name its flow no longer resolves
  would strand that step's runs.
  """

  alias Lagrange.Engine.Flow.Info

  @header """
  # Every step name each flow has held (`agents/FR-544`). Written by the
  # `flow steps` gate step, never by hand; rows are never removed.
  """

  @type row :: {String.t(), String.t()}

  @doc """
  The rows of `register` with each current step of `flows` joined, and a
  finding for each row whose flow does not resolve it. A row of a flow
  listed in `retired_flows` resolves.
  """
  @spec check([row()], [module()], [module()]) :: {[row()], [String.t()]}
  def check(register, flows, retired_flows) do
    current =
      for flow <- flows, step <- Info.all_steps(flow), do: {name(flow), to_string(step.name)}

    by_name = Map.new(flows, &{name(&1), &1})
    retired = MapSet.new(retired_flows, &name/1)

    findings =
      for {flow, step} <- register,
          not MapSet.member?(retired, flow),
          finding = finding(Map.get(by_name, flow), flow, step),
          do: finding

    {Enum.sort(Enum.uniq(register ++ current)), Enum.uniq(findings)}
  end

  defp finding(nil, flow, _step),
    do:
      "#{flow} is gone, and its runs with it; list it under `retired_flows:` " <>
        "in the product's pipeline registry"

  defp finding(module, flow, step) do
    if not resolves?(module, step),
      do:
        "#{flow} #{step}: no step, `was:` or `retire` resolves it; add `was: [:#{step}]` " <>
          "to the step that took its place, or `retire :#{step}, resume_at: :<step>`"
  end

  defp resolves?(module, step) do
    Info.resolve(module, String.to_existing_atom(step)) != :error
  rescue
    ArgumentError -> false
  end

  @doc "The rows of the register at `path`; none when it does not exist."
  @spec read(Path.t()) :: [row()]
  def read(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            not String.starts_with?(line, "#"),
            [flow, step] = String.split(line, " ", trim: true),
            do: {flow, step}

      {:error, :enoent} ->
        []
    end
  end

  @doc "Writes `rows` to the register at `path`."
  @spec write(Path.t(), [row()]) :: :ok
  def write(path, rows) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, [@header | for({flow, step} <- rows, do: "#{flow} #{step}\n")])
  end

  @doc "The native flows among `modules`."
  @spec flows([module()]) :: [module()]
  def flows(modules) do
    Enum.filter(modules, fn module ->
      Code.ensure_loaded?(module) and function_exported?(module, :spark_is, 0) and
        Info.native?(module)
    end)
  end

  defp name(module), do: inspect(module)
end
