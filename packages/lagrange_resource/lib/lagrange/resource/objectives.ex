defmodule Lagrange.Resource.Objectives.Slo do
  @moduledoc "One declared objective on an action (`observability/FR-005`)."
  @moduledoc tier: :internal
  defstruct [:target, :p50, :p90, :p95, :p99, :success, :__spark_metadata__]
  @type t :: %__MODULE__{}
end

defmodule Lagrange.Resource.Objectives.Funnel do
  @moduledoc "One funnel step an action reaches (`observability/FR-008`)."
  @moduledoc tier: :internal
  defstruct [:name, :step, :on, :__spark_metadata__]
  @type t :: %__MODULE__{}
end

defmodule Lagrange.Resource.Objectives.EditOfRun do
  @moduledoc "An action that edits a run's output (`observability/FR-007`)."
  @moduledoc tier: :internal
  defstruct [:action, :run, :size, :__spark_metadata__]
  @type t :: %__MODULE__{}
end

defmodule Lagrange.Resource.Objectives do
  @moduledoc """
  A resource's `observability` section (`observability/FR-005`,
  `observability/FR-008`): `slo` on an action, `funnel` steps reached by an
  action, and `edit_of_run`. Part of the `Lagrange.Resource` extension.
  """

  alias Lagrange.Resource.Objectives.{EditOfRun, Funnel, Slo}

  @slo %Spark.Dsl.Entity{
    name: :slo,
    describe: "An objective on the action it names.",
    target: Slo,
    args: [:target],
    examples: ["slo :publish, p95: 800, success: 0.99"],
    schema: [
      target: [type: :atom, required: true, doc: "The action."],
      p50: [type: :pos_integer],
      p90: [type: :pos_integer],
      p95: [type: :pos_integer],
      p99: [type: :pos_integer],
      success: [type: :float]
    ]
  }

  @funnel %Spark.Dsl.Entity{
    name: :funnel,
    describe: "A funnel step reached when the action commits.",
    target: Funnel,
    args: [:name],
    examples: ["funnel :activation, step: :first_publish, on: :publish"],
    schema: [
      name: [type: :atom, required: true],
      step: [type: :atom, required: true],
      on: [type: :atom, required: true, doc: "The action."]
    ]
  }

  @edit_of_run %Spark.Dsl.Entity{
    name: :edit_of_run,
    describe: "The action edits a run's output; its size is measured.",
    target: EditOfRun,
    args: [:action],
    examples: ["edit_of_run :revise, run: :run_id, size: :edit_size"],
    schema: [
      action: [type: :atom, required: true],
      run: [type: :atom, required: true, doc: "The attribute holding the run id."],
      size: [type: :atom, required: true, doc: "The attribute holding the edit's size."]
    ]
  }

  @doc false
  def section,
    do: %Spark.Dsl.Section{
      name: :observability,
      describe: "The resource's objectives, funnel steps and run edits.",
      examples: [
        """
        observability do
          slo :publish, p95: 800, success: 0.99
          funnel :activation, step: :first_publish, on: :publish
        end
        """
      ],
      entities: [@slo, @funnel, @edit_of_run]
    }

  @doc "The declared objectives of `resource`."
  @spec slos(module()) :: [Slo.t()]
  def slos(resource), do: entities(resource, Slo)

  @doc "The declared funnel steps of `resource`."
  @spec funnels(module()) :: [Funnel.t()]
  def funnels(resource), do: entities(resource, Funnel)

  defp entities(resource, struct) do
    if Code.ensure_loaded?(resource) and function_exported?(resource, :spark_dsl_config, 0) and
         Lagrange.Resource in Spark.extensions(resource) do
      resource
      |> Spark.Dsl.Extension.get_entities([:observability])
      |> Enum.filter(&is_struct(&1, struct))
    else
      []
    end
  end

  @doc "The store a funnel step is written to: `config :lagrange_resource, :funnel_store`."
  @spec funnel_store() :: module() | nil
  def funnel_store, do: Lagrange.Config.get_env(:lagrange_resource, :funnel_store)
end

defmodule Lagrange.Resource.Transformers.Observability do
  @moduledoc """
  Adds `ReportTenant` to every create, update and destroy, and
  `RecordFunnelStep` to each action a `funnel` names (`observability/FR-001`,
  `observability/FR-008`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Resource.Changes.RecordFunnelStep
  alias Lagrange.Resource.Changes.ReportTenant
  alias Lagrange.Resource.Objectives.Funnel
  alias Spark.Dsl.Transformer

  @impl true
  def after?(Ash.Resource.Transformers.SetPrimaryActions), do: true
  def after?(_), do: false

  @impl true
  def transform(dsl) do
    funnels =
      dsl |> Transformer.get_entities([:observability]) |> Enum.filter(&is_struct(&1, Funnel))

    dsl =
      dsl
      |> Transformer.get_entities([:actions])
      |> Enum.filter(&(Map.get(&1, :type) in [:create, :update, :destroy]))
      |> Enum.reduce(dsl, fn action, dsl ->
        added =
          [change({ReportTenant, []})] ++
            for funnel <- funnels,
                funnel.on == action.name,
                do: change({RecordFunnelStep, funnel: funnel.name, step: funnel.step})

        Transformer.replace_entity(
          dsl,
          [:actions],
          %{action | changes: action.changes ++ added},
          &(Map.get(&1, :type) == action.type and &1.name == action.name)
        )
      end)

    {:ok, dsl}
  end

  defp change(module_opts),
    do: %Ash.Resource.Change{
      change: module_opts,
      only_when_valid?: true,
      always_atomic?: false,
      where: []
    }
end

defmodule Lagrange.Resource.Verifiers.Observability do
  @moduledoc "Refuses an `slo`, `funnel` or `edit_of_run` on an undeclared action (`observability/FR-005`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Spark.Dsl.Verifier

  @impl true
  def verify(dsl) do
    module = Verifier.get_persisted(dsl, :module)
    actions = dsl |> Verifier.get_entities([:actions]) |> MapSet.new(& &1.name)

    problems =
      for entity <- Verifier.get_entities(dsl, [:observability]),
          message = problem(entity, actions),
          do: message

    case problems do
      [] ->
        :ok

      [message | _] ->
        {:error,
         Spark.Error.DslError.exception(module: module, path: [:observability], message: message)}
    end
  end

  defp problem(%Lagrange.Resource.Objectives.Slo{} = slo, actions) do
    cond do
      not MapSet.member?(actions, slo.target) ->
        "slo names #{inspect(slo.target)}, which is not an action of this resource"

      is_float(slo.success) and (slo.success <= 0 or slo.success >= 1) ->
        "slo success #{slo.success} is outside (0, 1)"

      Enum.all?([slo.p50, slo.p90, slo.p95, slo.p99, slo.success], &is_nil/1) ->
        "slo declares no objective: give p50, p90, p95, p99 or success"

      true ->
        nil
    end
  end

  defp problem(%{on: action, name: name}, actions) do
    if MapSet.member?(actions, action),
      do: nil,
      else:
        "funnel #{inspect(name)} names #{inspect(action)}, which is not an action of this resource"
  end

  defp problem(%{action: action}, actions) do
    if MapSet.member?(actions, action),
      do: nil,
      else: "edit_of_run names #{inspect(action)}, which is not an action of this resource"
  end
end

defmodule Lagrange.Resource.Changes.ReportTenant do
  @moduledoc "Hands the changeset's `tenant_id` to the open action span (`observability/FR-001`)."
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      Lagrange.Resource.Span.report_tenant(tenant_id(changeset))
      changeset
    end)
  end

  @impl true
  def atomic(_changeset, _opts, _context), do: :ok

  defp tenant_id(changeset) do
    if Ash.Resource.Info.attribute(changeset.resource, :tenant_id) do
      Ash.Changeset.get_attribute(changeset, :tenant_id)
    end
  end
end

defmodule Lagrange.Resource.Changes.RecordFunnelStep do
  @moduledoc """
  Writes one funnel row in the action's transaction, from an `after_action`
  (`observability/FR-008`), so a rollback removes it with the action.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, opts, context) do
    Ash.Changeset.after_action(changeset, fn _changeset, record ->
      case Lagrange.Resource.Objectives.funnel_store() do
        nil ->
          {:ok, record}

        store ->
          row = %{
            tenant_id: Map.get(record, :tenant_id),
            funnel: Keyword.fetch!(opts, :funnel),
            step: Keyword.fetch!(opts, :step),
            actor_kind: Lagrange.Resource.Span.actor_kind(context.actor),
            subject_id: subject_id(changeset.resource, record)
          }

          case store.record(row) do
            {:ok, _row} -> {:ok, record}
            {:error, error} -> {:error, error}
          end
      end
    end)
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  defp subject_id(resource, record) do
    case Ash.Resource.Info.primary_key(resource) do
      [key] -> to_string(Map.get(record, key))
      keys -> Enum.map_join(keys, ":", &to_string(Map.get(record, &1)))
    end
  end
end
