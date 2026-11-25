defmodule Lagrange.Resource.Effects do
  @moduledoc """
  The `effects` section (`platform/FR-021`, `platform/FR-022`): an action's
  side effects, declared next to it and recorded in its transaction through
  the outbox `config :lagrange_resource, :effects_outbox` names.

      effects do
        effect :send_invitation,
          on: [:invite],
          run: MyApp.Effects.SendInvitation,
          key: expr(id),
          retry: 5
      end

  `on:` takes action names or action types. `key:` defaults to the primary
  key, `payload:` to `%{id, tenant_id}`, `when:` to always. Each takes an
  attribute name, a one-argument function of the record, or an expression.
  `payload:` also takes a two-argument function of the record and the
  action's changeset, for what the action's arguments carry; recorded by
  hand, the changeset is `nil`.
  """
  @moduledoc tier: :extension

  alias Lagrange.Resource.Effects.Declared

  @effect %Spark.Dsl.Entity{
    name: :effect,
    target: Declared,
    args: [:name],
    no_depend_modules: [:run],
    describe: "One side effect of the actions `on:` names, recorded with their commit.",
    examples: ["effect :send_invitation, on: [:invite], run: MyApp.Effects.SendInvitation"],
    schema: [
      name: [type: :atom, required: true, doc: "The effect's name, unique across the platform."],
      on: [
        type: {:wrap_list, :atom},
        required: true,
        doc:
          "Action names, or the types `:create`, `:update`, `:destroy`. " <>
            "A generic action records its effects itself, with `enqueue/4`."
      ],
      run: [
        type: :atom,
        required: true,
        doc: "A module implementing `Lagrange.Resource.Effect`."
      ],
      key: [type: :any, doc: "The idempotency key. Defaults to the primary key."],
      payload: [type: :any, doc: "What the target receives. Defaults to `%{id, tenant_id}`."],
      retry: [type: :pos_integer, default: 5, doc: "Attempts before the run is discarded."],
      when: [type: :any, doc: "Records the effect only when this holds for the record."]
    ]
  }

  @effects %Spark.Dsl.Section{
    name: :effects,
    describe: "Side effects of this resource's actions, run from the outbox.",
    examples: [
      """
      effects do
        effect :send_invitation,
          on: [:invite, :reissue],
          run: MyApp.Accounts.Effects.SendInvitation,
          retry: 5
      end
      """
    ],
    entities: [@effect]
  }

  use Spark.Dsl.Extension,
    sections: [@effects],
    transformers: [Lagrange.Resource.Effects.Transformers.AddRecord],
    verifiers: [Lagrange.Resource.Effects.Verifiers.Declarations]

  @doc "The outbox `config :lagrange_resource, :effects_outbox` names."
  @spec outbox() :: module()
  def outbox, do: Lagrange.Config.seam!(:lagrange_resource, :effects_outbox)

  @doc """
  Binds a fake for effect `name` in the calling process and the processes it
  starts: a module implementing `Lagrange.Resource.Effect` or a two-argument
  function.
  """
  @spec bind(atom(), module() | (map(), map() -> term())) :: :ok
  def bind(name, fake) when is_atom(name) and (is_atom(fake) or is_function(fake, 2)) do
    Process.put({__MODULE__, name}, fake)
    :ok
  end

  @doc "Runs effect `name`'s bound fake, else `target`, and answers `:ok` or `{:error, reason}`."
  @spec run(atom(), module(), map(), map()) :: :ok | {:error, term()}
  def run(name, target, payload, context) do
    result =
      case Lagrange.Resource.Binding.lookup({__MODULE__, name}) do
        nil -> target.run(payload, context)
        fake when is_function(fake, 2) -> fake.(payload, context)
        fake -> fake.run(payload, context)
      end

    case result do
      :ok -> :ok
      {:ok, _value} -> :ok
      {:error, reason} -> {:error, reason}
      other -> {:error, {:unexpected, other}}
    end
  end

  @doc """
  Records effect `name` of `record` by hand: from a generic action's
  implementation, inside its transaction, or from scripts and repair.
  `key:` and `payload:` replace the declared ones. A second recording of one
  key answers `{:ok, :duplicate}`.
  """
  @spec enqueue(Ash.Resource.Record.t(), atom(), atom() | nil, keyword()) ::
          {:ok, :recorded | :duplicate} | {:error, term()}
  def enqueue(%resource{} = record, name, action \\ nil, overrides \\ []) do
    case Lagrange.Resource.Effects.Info.effect(resource, name) do
      nil ->
        {:error, {:unknown_effect, resource, name}}

      effect ->
        effect
        |> entry(resource, action, record)
        |> override(overrides)
        |> outbox().record()
    end
  end

  defp override(entry, overrides) do
    Enum.reduce(overrides, entry, fn
      {:key, key}, entry -> %{entry | key: to_string(key)}
      {:payload, payload}, entry -> %{entry | payload: stringify(payload)}
    end)
  end

  defp stringify(payload), do: Map.new(payload, fn {k, v} -> {to_string(k), v} end)

  @doc "Whether `effect`'s `when:` holds for `record`."
  @spec applies?(Declared.t(), module(), Ash.Resource.Record.t()) :: boolean()
  def applies?(%Declared{when: nil}, _resource, _record), do: true

  def applies?(%Declared{when: condition}, resource, record),
    do: evaluate(condition, resource, record) == true

  @doc "The outbox entry recording `effect` for `record`."
  @spec entry(
          Declared.t(),
          module(),
          atom() | nil,
          Ash.Resource.Record.t(),
          Ash.Changeset.t() | nil
        ) :: Lagrange.Resource.Effects.Outbox.entry()
  def entry(%Declared{} = effect, resource, action, record, changeset \\ nil) do
    %{
      effect: effect.name,
      key: to_string(key(effect, resource, record)),
      resource: resource,
      action: action,
      tenant_id: tenant_id(record),
      payload: payload(effect, resource, record, changeset),
      retry: effect.retry
    }
  end

  defp key(%Declared{key: nil}, resource, record) do
    case Ash.Resource.Info.primary_key(resource) do
      [field] -> Map.fetch!(record, field)
      fields -> Enum.map_join(fields, ":", &to_string(Map.fetch!(record, &1)))
    end
  end

  defp key(%Declared{key: key}, resource, record), do: evaluate(key, resource, record)

  defp payload(%Declared{payload: nil}, _resource, record, _changeset),
    do: %{"id" => Map.get(record, :id), "tenant_id" => tenant_id(record)}

  defp payload(%Declared{payload: fun}, _resource, record, changeset) when is_function(fun, 2),
    do: record |> fun.(changeset) |> stringify()

  defp payload(%Declared{payload: payload}, resource, record, _changeset),
    do: payload |> evaluate(resource, record) |> stringify()

  defp tenant_id(record) do
    case Map.get(record, :tenant_id) do
      nil -> nil
      id -> to_string(id)
    end
  end

  defp evaluate(field, _resource, record) when is_atom(field), do: Map.get(record, field)
  defp evaluate(fun, _resource, record) when is_function(fun, 1), do: fun.(record)

  defp evaluate(expression, resource, record) do
    case Ash.Expr.eval(expression, record: record, resource: resource) do
      {:ok, value} ->
        value

      {:error, error} ->
        raise Ash.Error.to_ash_error(error)

      :unknown ->
        raise ArgumentError, "cannot evaluate #{inspect(expression)} for #{inspect(resource)}"
    end
  end
end
