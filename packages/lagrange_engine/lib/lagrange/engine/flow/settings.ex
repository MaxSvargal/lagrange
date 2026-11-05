defmodule Lagrange.Engine.Flow.Settings do
  @moduledoc """
  A flow's settings (`engine/FR-552`, `engine/FR-553`): the code defaults its
  `settings` section declares, a tenant's values checked and cast through
  that schema, and the values a run resolves as `code default < tenant row`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Flow.Dsl.Choice
  alias Lagrange.Engine.Flow.Dsl.Setting
  alias Lagrange.Engine.Flow.Info

  @doc "The code default of every declared key, cast through its type."
  @spec defaults(module()) :: map()
  def defaults(flow), do: Map.new(keys(flow), &{&1.name, default(&1)})

  @doc """
  Casts a tenant's `values`, keyed by name as atoms or strings, through the
  flow's schema: the cast values by key, or one `{key, message}` per key
  that is unknown, of the wrong type or outside its choice.
  """
  @spec cast(module(), map()) :: {:ok, map()} | {:error, [{String.t(), String.t()}]}
  def cast(flow, values) do
    declared = Map.new(keys(flow), &{to_string(&1.name), &1})

    {cast, errors} =
      Enum.reduce(values, {%{}, []}, fn {key, value}, {cast, errors} ->
        key = to_string(key)

        case Map.fetch(declared, key) do
          {:ok, declaration} ->
            case cast_value(declaration, value) do
              {:ok, value} -> {Map.put(cast, declaration.name, value), errors}
              {:error, message} -> {cast, [{key, message} | errors]}
            end

          :error ->
            {cast, [{key, "is not a setting of #{inspect(flow)}"} | errors]}
        end
      end)

    if errors == [], do: {:ok, cast}, else: {:error, Enum.sort(errors)}
  end

  @doc "Cast values as a row stores them: string keys, each value dumped by its type."
  @spec dump(module(), map()) :: map()
  def dump(flow, cast) do
    for declaration <- keys(flow), Map.has_key?(cast, declaration.name), into: %{} do
      {type, constraints} = type(declaration)
      {:ok, value} = Ash.Type.dump_to_embedded(type, cast[declaration.name], constraints)
      {to_string(declaration.name), value}
    end
  end

  @doc """
  The values a run takes from a stored row: each declared key the row holds
  cast back through its type, every other key at its code default. A key the
  schema no longer declares, or no longer casts, is ignored.
  """
  @spec load(module(), map() | nil) :: map()
  def load(flow, stored) do
    stored = stored || %{}

    Map.new(keys(flow), fn declaration ->
      with {:ok, value} <- Map.fetch(stored, to_string(declaration.name)),
           {:ok, value} <- cast_value(declaration, value) do
        {declaration.name, value}
      else
        _absent -> {declaration.name, default(declaration)}
      end
    end)
  end

  @doc """
  The settings a run of `flow` admitted now for `tenant_id` takes: the
  tenant's current row over the code defaults, and that row's version, or
  `nil` when only code defaults apply (`engine/FR-553`).
  """
  @spec resolve(module(), Ecto.UUID.t()) :: {map(), pos_integer() | nil}
  def resolve(flow, tenant_id) do
    case current(flow, tenant_id) do
      nil -> {defaults(flow), nil}
      row -> {load(flow, row.values), row.version}
    end
  end

  defp current(flow, tenant_id) do
    if keys(flow) == [] do
      nil
    else
      Lagrange.Engine.FlowSettings
      |> Ash.Query.for_read(:current, %{flow: Lagrange.Engine.Pipelines.name(flow)},
        tenant: tenant_id,
        authorize?: false
      )
      |> Ash.read_one!()
    end
  end

  defp keys(flow), do: Info.settings(flow) ++ Info.choices(flow)

  defp default(%Choice{default: default}), do: default

  defp default(%Setting{} = setting) do
    {:ok, value} = cast_value(setting, setting.default)
    value
  end

  defp cast_value(declaration, value) do
    {type, constraints} = type(declaration)

    with {:ok, cast} <- Ash.Type.cast_input(type, value, constraints),
         {:ok, cast} <- Ash.Type.apply_constraints(type, cast, constraints),
         false <- is_nil(cast) do
      {:ok, cast}
    else
      _error -> {:error, message(declaration)}
    end
  end

  defp type(%Choice{values: values}), do: {Ash.Type.Atom, one_of: values}

  defp type(%Setting{type: type, constraints: constraints}),
    do: {Ash.Type.get_type(type), constraints}

  defp message(%Choice{values: values}),
    do: "must be one of #{Enum.map_join(values, ", ", &to_string/1)}"

  defp message(%Setting{type: type}), do: "is not a valid #{inspect(type)}"
end
