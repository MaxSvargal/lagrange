defmodule Axonn.Engine.Start do
  @moduledoc """
  Starts a flow from its form (`agents/FR-482`, `agents/FR-484`): the
  fields are cast by `Axonn.Engine.Fields`, the product's admission hook
  `config :axonn_engine, Axonn.Engine.Start, admit: {module, function}`
  answers `:ok` or `{:refuse, reasons}`, and the cast values become the
  run's input. A product without the hook admits every start.
  """

  require Logger

  alias Axonn.Engine.Fields
  alias Axonn.Engine.Flow.{Info, Runner}

  @type refusal :: {:invalid, [Fields.error()]} | {:refused, [String.t()]}

  @doc "The run's input for a start of `flow` on `params`, or why it is refused."
  @spec check(module(), map(), Axonn.Scope.t()) :: {:ok, map()} | {:error, refusal()}
  def check(flow, params, scope) do
    fields = (Info.form(flow) || %{fields: []}).fields
    drop_undeclared(flow, fields, params)

    case Fields.cast(fields, params, scope: scope) do
      {:ok, input} -> admit(scope, flow, input)
      {:error, errors} -> {:error, {:invalid, errors}}
    end
  end

  @doc "Checks a start of `flow` on `params`, then admits its run."
  @spec start(module(), map(), Axonn.Scope.t()) :: {:ok, Axonn.Engine.Run.t()} | {:error, term()}
  def start(flow, params, scope) do
    with {:ok, input} <- check(flow, params, scope) do
      Runner.start(flow, input, scope: scope)
    end
  end

  defp admit(scope, flow, input) do
    case Axonn.Config.get_env(:axonn_engine, __MODULE__, [])[:admit] do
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
