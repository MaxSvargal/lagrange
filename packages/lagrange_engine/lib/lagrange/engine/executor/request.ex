defmodule Lagrange.Engine.Executor.Request do
  @moduledoc """
  One executor call as `Lagrange.Engine.Executor.dispatch/2` sees it
  (`agents/FR-418`, `engine/FR-419`): who is called, at which version, for
  which operation, on which inputs, and in which executor mode. `run_scoped`
  names the input fields that identify this run rather than the call, and
  `run_values` the run's own values, replaced by placeholder wherever they
  appear before the request is digested.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Digest
  alias Lagrange.Engine.Key

  @run_scoped_fields [
    :run_id,
    :stage_id,
    :project_id,
    :thread_id,
    :environment_id,
    :workspace,
    :scratch,
    :session_id
  ]
  @shortest_value 4

  @enforce_keys [:executor_id, :version, :operation]
  defstruct [
    :executor_id,
    :version,
    :operation,
    :stage_id,
    :run_id,
    :tenant_id,
    :input_key,
    :workspace,
    :flow,
    :step,
    ordinal: 1,
    mode: :live,
    inputs: [],
    run_scoped: [],
    run_values: %{}
  ]

  @type mode :: :live | :record | :replay
  @type t :: %__MODULE__{
          executor_id: atom(),
          version: String.t(),
          operation: atom(),
          inputs: term(),
          run_scoped: [atom()],
          run_values: %{atom() => String.t() | nil},
          stage_id: String.t() | nil,
          run_id: String.t() | nil,
          tenant_id: String.t() | nil,
          input_key: String.t() | nil,
          workspace: String.t() | nil,
          flow: atom() | nil,
          step: atom() | nil,
          ordinal: pos_integer(),
          mode: mode()
        }

  @doc """
  The request with every run-scoped value replaced by its placeholder. A
  plain map's run-scoped fields are #{inspect(@run_scoped_fields)}.
  """
  @spec canonical(t() | map()) :: map()
  def canonical(%__MODULE__{} = request) do
    values =
      Map.merge(%{run_id: request.run_id, stage_id: request.stage_id}, request.run_values)

    %{
      executor_id: request.executor_id,
      version: request.version,
      operation: request.operation,
      inputs: drop_fields(request.inputs, request.run_scoped)
    }
    |> replace(placeholders(values))
  end

  def canonical(request) when is_map(request) do
    {values, rest} = Map.split(request, @run_scoped_fields)
    replace(rest, placeholders(values))
  end

  @doc "The digest of the canonical request."
  @spec digest(t() | map()) :: String.t()
  def digest(request), do: request |> canonical() |> jsonable() |> Digest.canonical()

  @doc "The call's request key (`engine/FR-419`)."
  @spec key(t()) :: Key.t()
  def key(%__MODULE__{} = request) do
    Key.derive(%{
      input_key: request.input_key,
      call: request.operation,
      ordinal: request.ordinal,
      executor: request.executor_id,
      version: request.version,
      request: canonical(request)
    })
  end

  defp drop_fields(inputs, []), do: inputs

  defp drop_fields(inputs, fields) when is_map(inputs) and not is_struct(inputs),
    do: Map.drop(inputs, fields)

  defp drop_fields(inputs, fields) when is_list(inputs) do
    Enum.reject(inputs, fn
      {name, _value} when is_atom(name) -> name in fields
      _other -> false
    end)
  end

  defp drop_fields(inputs, _fields), do: inputs

  defp placeholders(values) do
    values
    |> Enum.filter(fn {_name, value} ->
      is_binary(value) and byte_size(value) >= @shortest_value
    end)
    |> Enum.map(fn {name, value} -> {value, "<#{name}>"} end)
    |> Enum.uniq_by(&elem(&1, 0))
    |> Enum.sort_by(fn {value, _placeholder} -> byte_size(value) end, :desc)
  end

  defp replace(term, []), do: term
  defp replace(text, pairs) when is_binary(text), do: Enum.reduce(pairs, text, &swap/2)
  defp replace(%_{} = struct, _pairs), do: struct

  defp replace(map, pairs) when is_map(map),
    do: Map.new(map, fn {key, value} -> {key, replace(value, pairs)} end)

  defp replace(list, pairs) when is_list(list), do: Enum.map(list, &replace(&1, pairs))

  defp replace(tuple, pairs) when is_tuple(tuple),
    do: tuple |> Tuple.to_list() |> replace(pairs) |> List.to_tuple()

  defp replace(other, _pairs), do: other

  defp swap({value, placeholder}, text), do: String.replace(text, value, placeholder)

  defp jsonable(%{__struct__: _} = struct), do: inspect(struct)
  defp jsonable(map) when is_map(map), do: Map.new(map, fn {k, v} -> {k, jsonable(v)} end)
  defp jsonable(list) when is_list(list), do: Enum.map(list, &jsonable/1)
  defp jsonable(tuple) when is_tuple(tuple), do: tuple |> Tuple.to_list() |> jsonable()
  defp jsonable(other), do: other
end
