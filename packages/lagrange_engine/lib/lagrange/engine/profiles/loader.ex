defmodule Lagrange.Engine.Profiles.Loader do
  @moduledoc """
  Reads the registry for the resolver: the place `Lagrange.Engine.Profiles`'
  pure functions get their `%Context{}` from.

  A registry that cannot be read is never a failed launch (`agents/FR-275/S3`):
  every read here falls back to the shipped defaults and says so.

  `tiers/0` is the tier bindings in force: the shipped ones
  (`Profiles.Defaults.tiers/0`, from this environment's `Cli.Args`
  configuration) overlaid with each tier's current `Lagrange.ModelAccess.Tier`
  row that the catalog accepts. A row it does not accept is stale
  (`model-access/FR-028/S2`): the tier keeps its shipped binding, the row is
  logged, and `stale_tiers/0` names it for the admin home page.

  `context/2` is the one read a launch makes: the current layers that may
  apply to its subject, the tier bindings, and its plan's cap.
  """
  @moduledoc tier: :public

  require Logger

  require Ash.Query

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Profiles.Layer
  alias Lagrange.Engine.Profiles.Changes.Validate
  alias Lagrange.Engine.Profiles.Context
  alias Lagrange.Engine.Profiles.Defaults
  alias Lagrange.Engine.Profiles.LoadedLayer
  alias Lagrange.Engine.Profiles.Subjects
  alias Lagrange.Engine.Models

  @scopes [:plan, :tenant_id, :route, :arm, :run_id]

  @type binding :: %{
          model: String.t(),
          provider: atom(),
          backend: :delegated_cli | :api,
          version: pos_integer() | :default
        }

  @doc """
  The resolver's context for a launch of `subject` in `run`.

  `run` is an `Lagrange.Engine.Run`, a map naming some of `tenant_id`,
  `plan`, `route`, `arm` and `run_id` (the admin matrix, `mix
  lagrange.config.resolve`), or `nil` for the global layers alone. A tenant
  with no `plan` given is read for it. `subject` narrows the layers read to
  its chain; `nil` reads every subject's.

  Never raises (`agents/FR-275/S3`): a registry that cannot be read gives
  `Context.unavailable/1`, on which every value is the shipped default, and
  a warning.
  """
  @spec context(Run.t() | map() | nil, Subjects.subject() | nil) :: Context.t()
  def context(run, subject) do
    scope = scope(run)

    try do
      read_context(scope, subject)
    rescue
      error ->
        Logger.warning(
          "profiles: registry unreadable, #{subject || "every subject"} runs on the " <>
            "shipped defaults: #{Exception.message(error)}"
        )

        Context.unavailable(Map.to_list(scope))
    end
    |> resident()
  end

  # `model-access/FR-064`: read on both paths, so an unreadable registry
  # still keeps classified data inside the residency.
  defp resident(%Context{} = context) do
    case Models.residency() do
      residency when residency in [nil, %{}] ->
        context

      residency ->
        tiers = context.tiers || Defaults.tiers()

        %{
          context
          | residency: residency,
            candidates:
              Map.new(tiers, fn {tier, binding} -> {tier, Models.candidates(binding)} end)
        }
    end
  end

  defp scope(%Run{} = run),
    do: %{
      tenant_id: run.tenant_id,
      run_id: run.id,
      route: run.route,
      arm: Lagrange.Engine.Evals.Experiments.resolving_arm(run)
    }

  defp scope(%{} = fields), do: Map.take(fields, @scopes)
  defp scope(nil), do: %{}

  defp read_context(scope, subject) do
    plan = Map.get_lazy(scope, :plan, fn -> plan(scope[:tenant_id]) end)
    scope = Map.put(scope, :plan, plan)

    struct(
      %Context{layers: layers(subject, scope), tiers: tiers(), cap: cap(plan), registry: :ok},
      Map.to_list(scope)
    )
  end

  defp plan(nil), do: nil

  defp plan(tenant_id) do
    tenant_id
    |> Lagrange.Engine.Tenants.fetch!([:id, :plan])
    |> Map.fetch!(:plan)
  end

  # The current rows of the subject's chain at the global scope or at one of
  # this launch's keys. The resolver matches each key to its kind, so a
  # route that shares a tenant's id is still not that tenant.
  defp layers(subject, scope) do
    keys =
      scope
      |> Map.take([:plan, :tenant_id, :route, :arm, :run_id])
      |> Map.values()
      |> Enum.reject(&is_nil/1)
      |> Enum.map(&to_string/1)

    Layer
    |> Ash.Query.for_read(:current, %{}, authorize?: false)
    |> Ash.Query.filter(scope_kind == :global or scope_key in ^keys)
    |> then(fn query ->
      if subject,
        do: Ash.Query.filter(query, subject in ^Subjects.chain(subject)),
        else: query
    end)
    |> Ash.read!(authorize?: false)
    |> Enum.map(&layer/1)
  end

  @doc "A registry row as the resolver reads it."
  @spec layer(Layer.t()) :: LoadedLayer.t()
  def layer(%Layer{} = row) do
    %LoadedLayer{
      scope: row.scope_kind,
      scope_key: row.scope_key,
      subject: row.subject,
      settings: row.settings || %{},
      version: row.version,
      retired: row.retired
    }
  end

  defp cap(nil), do: nil

  defp cap(plan) do
    case Models.current_plan_caps!(
           authorize?: false,
           query: [filter: [plan: plan], limit: 1]
         ) do
      [cap] ->
        %{
          plan: cap.plan,
          max_tier: cap.max_tier,
          max_effort: cap.max_effort,
          stage_budget_usd: cap.stage_budget_usd,
          run_budget_usd: cap.run_budget_usd,
          fast_output: Map.get(cap, :fast_output, false),
          version: cap.version
        }

      [] ->
        nil
    end
  end

  @doc "The tier bindings in force, each `%{model, provider, backend, version}`."
  @spec tiers() :: %{atom() => binding() | nil}
  def tiers do
    {bindings, _stale} = read_tiers()
    bindings
  end

  @doc "The current tier rows the catalog does not accept, with why."
  @spec stale_tiers() :: [
          %{
            name: atom(),
            model: String.t(),
            provider: atom(),
            version: pos_integer(),
            reason: String.t()
          }
        ]
  def stale_tiers do
    {_bindings, stale} = read_tiers()
    stale
  end

  defp read_tiers do
    Enum.reduce(current_tiers(), {Defaults.tiers(), []}, fn tier, {bindings, stale} ->
      case Models.check(tier.model, tier.provider) do
        :ok ->
          binding = %{
            model: tier.model,
            provider: tier.provider,
            backend: Map.get(tier, :backend) || :delegated_cli,
            version: tier.version
          }

          {Map.put(bindings, tier.name, binding), stale}

        {:error, reason} ->
          {bindings,
           [
             %{
               name: tier.name,
               model: tier.model,
               provider: tier.provider,
               version: tier.version,
               reason: Validate.refusal(reason, tier.model, tier.provider)
             }
             | stale
           ]}
      end
    end)
  end

  defp current_tiers do
    case Models.current_tiers(authorize?: false) do
      {:ok, tiers} ->
        tiers

      {:error, error} ->
        Logger.warning(
          "profiles: tier bindings unreadable, shipped ones used: #{Exception.message(error)}"
        )

        []
    end
  rescue
    error ->
      Logger.warning(
        "profiles: tier bindings unreadable, shipped ones used: #{Exception.message(error)}"
      )

      []
  end
end
