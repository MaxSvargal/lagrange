defmodule Axonn.Engine.Roles.Model.Identity do
  @moduledoc """
  Who is writing a transcript row, for a producer that is not a role.

  The absorbers behind `Axonn.Engine.Roles.Model.Transcript.streaming/3` read
  three fields of an `%Axonn.Engine.Roles.Context{}`: the run id, the stage id
  and the scope. The design fan-out has no role or `Stage` row, so this struct
  carries those three fields plus the producer a fan-out adds.

  ⚠️ The stage is optional here and not in `Context`: a role without a stage is
  a defect, so `from_context/1` is total and only a producer that genuinely has
  no stage builds one without.

  `decorate/2` adds `"variant_id"` and `"variant_name"` **only** when a producer
  is present, so a role's payload carries neither key. The name comes from what
  the platform assigned the variant before launch (its ordinal and its skill,
  from the product's lane assignment), never a second derivation.
  """

  require Logger

  alias Axonn.Engine.Roles.Context

  @enforce_keys [:run_id, :scope]
  defstruct [:run_id, :scope, :stage_id, :producer]

  @typedoc """
  A concurrent producer within one run. `id` separates its rows from every
  other producer's; `name` is what a reader sees instead of that id; `designer`,
  on a revision, is the design the person spoke to, as the person calls it.
  """
  @type producer :: %{
          required(:id) => String.t(),
          required(:name) => String.t(),
          optional(:designer) => String.t()
        }

  @type t :: %__MODULE__{
          run_id: String.t(),
          scope: Axonn.Scope.t(),
          stage_id: String.t() | nil,
          producer: producer() | nil
        }

  @doc """
  The identity of a role executing a stage.

  Total: a `Context` always carries a run, a stage and a scope, so this never
  produces a `nil` stage id.
  """
  @spec from_context(Context.t()) :: t()
  def from_context(%Context{run: run, stage: stage, scope: scope}) do
    %__MODULE__{run_id: run.id, stage_id: stage.id, scope: scope, producer: nil}
  end

  @doc """
  The identity of a producer that is not a role: a run, a scope, perhaps a
  stage, and the producer's own declaration.

  ⚠️ `stage_id` may be `nil`, and that is a stated outcome rather than a
  degraded one: a fan-out proceeds with a weaker attachment rather than not at all.
  """
  @spec new(String.t(), Axonn.Scope.t(), keyword()) :: t()
  def new(run_id, scope, opts \\ []) when is_binary(run_id) and run_id != "" do
    %__MODULE__{
      run_id: run_id,
      scope: scope,
      stage_id: Keyword.get(opts, :stage_id),
      producer: Keyword.get(opts, :producer)
    }
  end

  @doc """
  Accepts either shape, so the absorbers have one thing to read.

  A `Context` is converted; an identity is returned unchanged.
  """
  @spec wrap(t() | Context.t()) :: t()
  def wrap(%__MODULE__{} = identity), do: identity
  def wrap(%Context{} = context), do: from_context(context)

  @doc """
  Adds the producer's discriminator and name to a payload, or nothing at all.

  ⚠️ String keys, for `Axonn.Engine.Roles.Model.ToolCalls.payload/2`'s reason:
  `payload` is a `:map` column stored as `jsonb`, so an atom-keyed payload comes
  back from PostgreSQL with string keys and a reader comparing the live copy
  with the reloaded one would find two different maps.
  """
  @spec decorate(map(), t()) :: map()
  def decorate(payload, %__MODULE__{producer: nil}) when is_map(payload), do: payload

  def decorate(payload, %__MODULE__{producer: %{id: id, name: name} = producer})
      when is_map(payload) do
    payload
    |> Map.merge(%{"variant_id" => id, "variant_name" => name})
    |> then(&if(producer[:designer], do: Map.put(&1, "designer", producer.designer), else: &1))
  end

  @doc """
  Writes one `kind` run event for `identity`, its payload decorated. A failed
  write is logged as `what` and swallowed: losing one transcript row must not
  stop the run.
  """
  @spec emit(t(), atom(), map(), String.t()) :: :ok
  def emit(%__MODULE__{} = identity, kind, payload, what) do
    attrs = %{
      run_id: identity.run_id,
      kind: kind,
      stage_id: identity.stage_id,
      payload: decorate(payload, identity)
    }

    case Axonn.Engine.emit_run_event(attrs, scope: identity.scope) do
      {:ok, _event} ->
        :ok

      {:error, reason} ->
        Logger.warning("agents: run #{identity.run_id} #{what}: " <> inspect(reason))
        :ok
    end
  end
end
