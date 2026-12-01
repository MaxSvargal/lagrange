defmodule Lagrange.Engine.Profiles do
  @moduledoc """
  What a stage or an item runs with, resolved from layers over the shipped
  defaults (`agents/FR-275`, `FR-276`, `FR-277`, `model-access/FR-029`).

  `resolve/2` is pure: it takes no process state, no clock and no Repo, so
  the launch, the admin matrix, "explain" and `mix lagrange.config.resolve` all
  call it, and a test calls it without a database.
  `Lagrange.Engine.Profiles.Loader` is the only reader of the registry.

  The merge:

  1. Keep the layers that apply to this context and whose subject is in the
     subject's chain (`Subjects.chain/1`).
  2. Sort them by scope rank (`scope_ranks/0`, the one precedence order),
     then by subject depth (`coder` before `coder.plan`).
  3. Merge each layer's settings onto the defaults, a field at a time,
     recording the layer that set it.

  Then the attempt picks its rung of the ladder (`agents/FR-276`), and the
  plan's cap clamps the tier and the effort (`model-access/FR-029`). Last,
  the residency keeps the binding inside the jurisdictions the classes the
  call sends may go to (`Lagrange.Engine.Profiles.Residency`).
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Profiles.Context
  alias Lagrange.Engine.Profiles.Defaults
  alias Lagrange.Engine.Profiles.Layers
  alias Lagrange.Engine.Profiles.LoadedLayer
  alias Lagrange.Engine.Profiles.Profile
  alias Lagrange.Engine.Profiles.Residency
  alias Lagrange.Engine.Profiles.Resolved
  alias Lagrange.Engine.Profiles.Source
  alias Lagrange.Engine.Profiles.Subjects
  alias Lagrange.Engine.Models

  @operator_scopes [:global, :plan, :tenant, :route, :arm]

  # The one precedence order (`agents/FR-275`). The
  # shipped default ranks below every layer.
  @doc "The layer kinds, lowest first, with their ranks."
  @spec scope_ranks() :: keyword(pos_integer())
  def scope_ranks, do: Enum.with_index(Layers.names(), &{&1, &2 + 1})

  @doc "The scopes the engine writes for one run, never an operator."
  @spec run_scoped() :: [atom()]
  def run_scoped, do: Layers.run_scoped()

  @doc "The scopes an operator may publish a layer at."
  @spec operator_scopes() :: [atom()]
  def operator_scopes, do: @operator_scopes

  @doc "A scope kind from its string or atom form, or `nil`."
  @spec scope(atom() | String.t()) :: atom() | nil
  def scope(scope) when is_atom(scope), do: if(Keyword.has_key?(scope_ranks(), scope), do: scope)

  def scope(scope) when is_binary(scope),
    do: Enum.find(Layers.names(), &(Atom.to_string(&1) == scope))

  @doc "Resolves `subject` in `context`. Pure."
  @spec resolve(Subjects.subject(), Context.t()) :: Resolved.t()
  def resolve(subject, %Context{} = context) when is_binary(subject) do
    defaults = Defaults.for(subject)
    default_source = %Source{subject: subject}
    provenance = Map.new(Profile.fields(), &{&1, default_source})

    {profile, provenance} =
      context.layers
      |> applicable(subject, context)
      |> Enum.reduce({defaults, provenance}, &apply_layer/2)

    profile = within_ceiling(profile, subject)

    context
    |> launch(subject, profile, provenance)
    |> Map.put(:registry, context.registry)
  end

  @doc """
  What a run whose first stage is `subject` may spend, in USD
  (`agents/FR-424`): the applicable layers' `run_budget_usd`, else
  `Defaults.run_budget_usd/0`, clamped by the plan's cap last. Pure.
  """
  @spec run_budget(Subjects.subject(), Context.t()) :: Decimal.t()
  def run_budget(subject, %Context{} = context) when is_binary(subject) do
    context.layers
    |> applicable(subject, context)
    |> Enum.reduce(nil, fn layer, budget ->
      Map.get(layer_values(layer), :run_budget_usd, budget)
    end)
    |> clamp_budget(context.cap)
  end

  @doc "The layers of `layers` that apply to `subject` in `context`, in merge order."
  @spec applicable([LoadedLayer.t()], Subjects.subject(), Context.t()) :: [LoadedLayer.t()]
  def applicable(layers, subject, context) do
    chain = Subjects.chain(subject)
    ranks = scope_ranks()
    run_scoped = run_scoped()

    layers
    |> Enum.filter(fn layer ->
      not layer.retired and layer.subject in chain and applies?(layer, context, run_scoped)
    end)
    |> Enum.sort_by(fn layer ->
      {Keyword.fetch!(ranks, layer.scope), Subjects.depth(layer.subject),
       to_string(layer.scope_key), layer.version || 0}
    end)
  end

  defp applies?(%LoadedLayer{scope: :global}, _context, _run_scoped), do: true

  defp applies?(%LoadedLayer{scope: :plan, scope_key: key}, context, _run_scoped),
    do: matches?(key, context.plan)

  defp applies?(%LoadedLayer{scope: :tenant, scope_key: key}, context, _run_scoped),
    do: matches?(key, context.tenant_id)

  defp applies?(%LoadedLayer{scope: :route, scope_key: key}, context, _run_scoped),
    do: matches?(key, context.route)

  defp applies?(%LoadedLayer{scope: :arm, scope_key: key}, context, _run_scoped),
    do: matches?(key, context.arm)

  defp applies?(%LoadedLayer{scope: scope, scope_key: key}, context, run_scoped) do
    if scope in run_scoped, do: matches?(key, context.run_id), else: false
  end

  defp applies?(_unknown, _context, _run_scoped), do: false

  defp matches?(_key, nil), do: false
  defp matches?(key, value), do: to_string(key) == to_string(value)

  # ⚠️ A stored layer may hold a field `Profile` does not cast now: it is
  # read for the fields that do.
  defp apply_layer(%LoadedLayer{} = layer, {profile, provenance}) do
    values = layer_values(layer)

    source = %Source{
      scope: layer.scope,
      scope_key: layer.scope_key,
      subject: layer.subject,
      version: layer.version || :default
    }

    {Profile.merge(profile, values),
     Enum.reduce(Map.keys(values), provenance, &Map.put(&2, &1, source))}
  end

  defp layer_values(%LoadedLayer{} = layer) do
    case Profile.cast(layer.settings || %{}) do
      {:ok, values} -> values
      {:error, _problems} -> castable(layer.settings)
    end
  end

  defp castable(settings) when is_map(settings) do
    Enum.reduce(settings, %{}, fn {key, value}, acc ->
      case Profile.cast(%{key => value}) do
        {:ok, values} -> Map.merge(acc, values)
        {:error, _} -> acc
      end
    end)
  end

  defp castable(_settings), do: %{}

  defp within_ceiling(%Profile{max_turns: turns} = profile, subject) when is_integer(turns),
    do: %{profile | max_turns: min(turns, Defaults.ceiling(subject))}

  defp within_ceiling(profile, _subject), do: profile

  defp launch(context, subject, profile, provenance) do
    attempt = max(context.attempt || 1, 1)
    {rung_index, rung} = rung(profile.ladder, attempt)

    tier = (rung && rung.tier) || profile.tier
    tier_source = if rung && rung.tier, do: provenance.ladder, else: provenance.tier
    effort = rung && rung.effort

    {tier, tier_source} = clamp(:tier, tier, tier_source, context.cap)

    {fallback, fallback_source} =
      case profile.fallback_tier do
        :environment -> {nil, provenance.fallback_tier}
        tier -> clamp(:tier, tier, provenance.fallback_tier, context.cap)
      end

    {effort, effort_source} = clamp(:effort, effort, provenance.ladder, context.cap)

    tiers = context.tiers || Defaults.tiers()
    binding = bound(tiers, tier)
    fallback_binding = bound(tiers, fallback)

    {binding, resident, refusal} =
      case Residency.bind(context, tier, calls_tools?(profile)) do
        :unrestricted -> {binding, false, nil}
        {:ok, candidate} -> {candidate, true, nil}
        {:error, details} -> {binding, true, {:no_resident_provider, details}}
      end

    model = rung_model(rung, binding, tiers, context.cap) || (binding && binding.model)

    fallback_model =
      cond do
        resident -> nil
        profile.fallback_tier == :environment -> Defaults.fallback_model()
        true -> fallback_binding && fallback_binding.model
      end

    %Resolved{
      subject: subject,
      profile: profile,
      attempt: attempt,
      rung: rung_index,
      tier: tier,
      fallback_tier: fallback,
      effort: effort,
      model: model,
      provider: (binding && binding.provider) || :anthropic,
      backend: (binding && Map.get(binding, :backend)) || :delegated_cli,
      fallback_model: if(fallback_model == model, do: nil, else: fallback_model),
      max_turns: profile.max_turns,
      tools: profile.tools,
      platform_tools: profile.platform_tools,
      budget_usd: context.cap && context.cap[:stage_budget_usd],
      fast_output: (context.cap && context.cap[:fast_output]) == true,
      run_budget_usd: clamp_budget(profile.run_budget_usd, context.cap),
      provenance:
        provenance
        |> Map.put(:tier, tier_source)
        |> Map.put(:fallback_tier, fallback_source)
        |> Map.put(:effort, effort_source),
      refusal: refusal
    }
  end

  # A rung's model stands in for its tier's, on that tier's provider, unless
  # only a tier above the plan's cap binds it (`agents/FR-549`).
  defp rung_model(%{model: model}, %{provider: provider}, tiers, cap) when is_binary(model) do
    carried? =
      Models.check(model, provider) not in [
        {:error, :unknown_model},
        {:error, :provider_does_not_carry}
      ]

    if carried? and not above_cap?(model, tiers, cap), do: model
  end

  defp rung_model(_rung, _binding, _tiers, _cap), do: nil

  defp above_cap?(_model, _tiers, nil), do: false
  defp above_cap?(_model, _tiers, %{max_tier: nil}), do: false

  defp above_cap?(model, tiers, %{max_tier: max}) do
    ranks = for {tier, %{model: ^model}} <- tiers, do: Models.tier_rank(tier)
    ranks != [] and Enum.min(ranks) > Models.tier_rank(max)
  end

  defp calls_tools?(%Profile{tools: tools, platform_tools: platform_tools}),
    do: tools == :default or (is_list(tools) and tools != []) or platform_tools not in [nil, []]

  # The plan's cap applies last, after every layer.
  defp clamp_budget(nil, cap), do: clamp_budget(Defaults.run_budget_usd(), cap)

  defp clamp_budget(budget, %{run_budget_usd: %Decimal{} = max}),
    do: Decimal.min(budget, max)

  defp clamp_budget(budget, _cap), do: budget

  # Rung `min(attempt, length)`, 1-based; the last repeats.
  defp rung([], _attempt), do: {nil, nil}

  defp rung(ladder, attempt) do
    index = min(attempt, length(ladder))
    {index, Enum.at(ladder, index - 1)}
  end

  defp bound(tiers, tier) when is_atom(tier) and not is_nil(tier), do: Map.get(tiers, tier)
  defp bound(_tiers, _tier), do: nil

  defp clamp(_kind, nil, source, _cap), do: {nil, source}
  defp clamp(_kind, value, source, nil), do: {value, source}

  defp clamp(:tier, tier, source, %{max_tier: max} = cap) when not is_nil(max) do
    lower(tier, max, &Models.tier_rank/1, source, cap)
  end

  defp clamp(:effort, effort, source, %{max_effort: max} = cap) when not is_nil(max) do
    lower(effort, to_string(max), &Models.effort_rank/1, source, cap)
  end

  defp clamp(_kind, value, source, _cap), do: {value, source}

  defp lower(value, max, rank, source, cap) do
    case {rank.(value), rank.(max)} do
      {have, limit} when is_integer(have) and is_integer(limit) and have > limit ->
        {max, %{source | clamped_from: value, cap: %{plan: cap[:plan], version: cap[:version]}}}

      _within ->
        {value, source}
    end
  end

  @doc """
  The options the launch path passes `Lagrange.ModelAccess.Cli.Args`: model,
  fallback, effort, turns, tools, the tier (whose cross-kind fallback the
  harness reads, `model-access/FR-080`), off anthropic the provider by name,
  `backend: :api` when the tier binds that kind (`model-access/FR-051`), and
  `fast: true` when the plan's cap grants fast output (`model-access/FR-077`);
  the backend asks for it only of a model that offers it.
  The harness adapter turns the provider into its environment, so no
  credential crosses the port (`engine/FR-441`). A `nil` is kept, never
  dropped: `Lagrange.ModelAccess.Pins.selection/1` reads a present `nil` as
  "no flag", which is how a resolved "none" stays none.
  """
  @spec launch_opts(Resolved.t()) :: keyword()
  def launch_opts(%Resolved{} = resolved) do
    model = provider_model(resolved.model, resolved.provider)
    fallback = provider_model(resolved.fallback_model, resolved.provider)

    [
      model: model,
      fallback_model: fallback,
      effort: resolved.effort,
      max_turns: resolved.max_turns,
      tools: tools_arg(resolved.tools)
    ]
    |> then(fn opts ->
      case resolved.provider do
        provider when provider in [nil, :anthropic] -> opts
        provider -> Keyword.put(opts, :provider, provider)
      end
    end)
    |> then(fn opts ->
      if resolved.backend == :api, do: Keyword.put(opts, :backend, :api), else: opts
    end)
    |> then(fn opts ->
      if resolved.tier, do: Keyword.put(opts, :tier, resolved.tier), else: opts
    end)
    |> then(fn opts ->
      if resolved.fast_output, do: Keyword.put(opts, :fast, true), else: opts
    end)
    |> then(fn opts ->
      case resolved.budget_usd do
        nil -> opts
        budget -> Keyword.put(opts, :max_budget_usd, to_number(budget))
      end
    end)
  end

  defp provider_model(nil, _provider), do: nil
  defp provider_model(model, :anthropic), do: model
  defp provider_model(model, provider), do: Models.provider_id(model, provider) || model

  defp tools_arg(:default), do: "default"
  defp tools_arg(tools) when is_list(tools), do: tools

  defp to_number(%Decimal{} = decimal), do: Decimal.to_float(decimal)
  defp to_number(number), do: number

  @doc """
  The provenance as a JSON map for a manifest: field => `%{scope, scope_key,
  subject, version, clamped_from, cap}`, with `registry` beside it.
  """
  @spec provenance_json(Resolved.t()) :: map()
  def provenance_json(%Resolved{} = resolved) do
    resolved.provenance
    |> Map.new(fn {field, %Source{} = source} ->
      {Atom.to_string(field),
       %{
         "scope" => Atom.to_string(source.scope),
         "scope_key" => source.scope_key,
         "subject" => source.subject,
         "version" => version_json(source.version),
         "clamped_from" => source.clamped_from && to_string(source.clamped_from),
         "cap" => source.cap && Map.new(source.cap, fn {k, v} -> {to_string(k), json(v)} end)
       }}
    end)
  end

  defp version_json(:default), do: "default"
  defp version_json(version), do: version

  defp json(value) when is_atom(value) and not is_nil(value) and not is_boolean(value),
    do: Atom.to_string(value)

  defp json(value), do: value

  @doc "The resolved values a manifest records and digests: no provenance."
  @spec values_json(Resolved.t()) :: map()
  def values_json(%Resolved{} = resolved) do
    %{
      "subject" => resolved.subject,
      "tier" => json(resolved.tier),
      "fallback_tier" => json(resolved.fallback_tier),
      "provider" => json(resolved.provider),
      "model" => resolved.model,
      "fallback_model" => resolved.fallback_model,
      "effort" => resolved.effort,
      "rung" => resolved.rung,
      "max_turns" => resolved.max_turns,
      "tools" => tools_arg(resolved.tools),
      "platform_tools" => resolved.platform_tools
    }
    |> then(fn values ->
      if resolved.backend == :api, do: Map.put(values, "backend", "api"), else: values
    end)
    |> then(fn values ->
      if resolved.fast_output, do: Map.put(values, "fast_output", true), else: values
    end)
  end
end
