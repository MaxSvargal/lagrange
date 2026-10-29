defmodule Lagrange.Engine.Start do
  @moduledoc """
  Starts a flow from its form (`agents/FR-482`, `agents/FR-484`): the
  fields are cast by `Lagrange.Engine.Fields`, the product's admission hook
  `config :lagrange_engine, Lagrange.Engine.Start, admit: {module, function}`
  answers `:ok` or `{:refuse, reasons}`, and the cast values become the
  run's input. A product without the hook admits every start.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Fields
  alias Lagrange.Engine.Flow.Info

  @type refusal :: {:invalid, [Fields.error()]} | {:refused, [String.t()]}

  @doc "The run's input for a start of `flow` on `params`, or why it is refused."
  @spec check(module(), map(), Lagrange.Scope.t()) :: {:ok, map()} | {:error, refusal()}
  def check(flow, params, scope) do
    fields = (Info.form(flow) || %{fields: []}).fields
    drop_undeclared(flow, fields, params)

    case Fields.cast(fields, params, scope: scope) do
      {:ok, input} -> admit(scope, flow, input)
      {:error, errors} -> {:error, {:invalid, errors}}
    end
  end

  defp admit(scope, flow, input) do
    case Lagrange.Config.get_env(:lagrange_engine, __MODULE__, [])[:admit] do
      nil ->
        {:ok, input}

      {module, function} ->
        case apply(module, function, [scope, flow, input]) do
          :ok -> {:ok, input}
          {:refuse, reasons} -> {:error, {:refused, List.wrap(reasons)}}
        end
    end
  end

  defp drop_undeclared(flow, fields, params) do
    names = for field <- fields, do: to_string(field.name)

    case Enum.map(Map.keys(params), &to_string/1) -- names do
      [] ->
        :ok

      dropped ->
        Logger.warning(
          "start of #{inspect(flow)}: dropped keys its form does not declare: " <>
            Enum.join(dropped, ", ")
        )
    end
  end
end
