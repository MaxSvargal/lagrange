defmodule Lagrange.Engine.Profiles.LoadedLayer do
  @moduledoc """
  One profile layer as the resolver reads it: the settings one scope gives
  one subject, at one version (`Lagrange.Engine.Profiles.Layer`'s current row, or
  a run-scoped layer the engine wrote).

  `scope` is one of `Lagrange.Engine.Profiles.scope_ranks/0`'s kinds and
  `scope_key` names which one: the plan (`"free"`), the tenant id, the route,
  the arm, or for a run-scoped layer the run id. The global layer's key is
  `nil`.
  """
  @moduledoc tier: :internal

  defstruct [:scope, :scope_key, :subject, :settings, version: nil, retired: false]

  @type t :: %__MODULE__{
          scope: atom(),
          scope_key: String.t() | nil,
          subject: String.t(),
          settings: map(),
          version: pos_integer() | nil,
          retired: boolean()
        }
end

defmodule Lagrange.Engine.Profiles.Source do
  @moduledoc """
  Where one resolved field came from (`agents/FR-277`): the layer's scope,
  key, subject and version, or `scope: :default` and `version: :default` for
  the shipped value. A field a plan cap lowered names the value it asked for
  in `clamped_from` and the cap in `cap`.
  """

  @derive Jason.Encoder
  defstruct scope: :default,
            scope_key: nil,
            subject: nil,
            version: :default,
            clamped_from: nil,
            cap: nil

  @type t :: %__MODULE__{
          scope: atom(),
          scope_key: String.t() | nil,
          subject: String.t() | nil,
          version: pos_integer() | :default,
          clamped_from: term(),
          cap: map() | nil
        }
end

defmodule Lagrange.Engine.Profiles.Context do
  @moduledoc """
  Everything `Lagrange.Engine.Profiles.resolve/2` reads, gathered by
  `Lagrange.Engine.Profiles.Loader.context/2` or built by hand in a test.

    * `layers` -- every layer that may apply; the resolver keeps those whose
      scope matches this context and whose subject is in the chain;
    * `tiers` -- tier => `%{model:, provider:, version:}` or `nil`, the
      current bindings (`Defaults.tiers/0` when the registry has none);
    * `cap` -- the run's plan cap, `%{plan:, max_tier:, max_effort:,
      stage_budget_usd:, fast_output:, version:}`, or `nil` for none;
    * `plan`, `tenant_id`, `route`, `arm`, `run_id` -- which layers apply;
    * `attempt` -- the stage's attempt, which picks the ladder's rung;
    * `first_reader?` -- whether the stage is the first to read the
      person's words (`web_fetch: :first_reader`);
    * `registry` -- `:ok`, or `:unavailable` when the loader could not read
      it and every value is the shipped default.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Profiles.Defaults

  defstruct layers: [],
            tiers: nil,
            cap: nil,
            plan: nil,
            tenant_id: nil,
            route: nil,
            arm: nil,
            run_id: nil,
            attempt: 1,
            first_reader?: false,
            registry: :ok,
            sends: [],
            residency: nil,
            candidates: nil

  @type t :: %__MODULE__{
          layers: [Lagrange.Engine.Profiles.LoadedLayer.t()],
          tiers: map() | nil,
          cap: map() | nil,
          plan: atom() | String.t() | nil,
          tenant_id: String.t() | nil,
          route: String.t() | nil,
          arm: String.t() | nil,
          run_id: String.t() | nil,
          attempt: pos_integer(),
          first_reader?: boolean(),
          registry: :ok | :unavailable,
          sends: [atom()],
          residency: %{atom() => [atom()]} | nil,
          candidates: %{atom() => [map()]} | nil
        }

  @doc "A context with no registry: every value is the shipped default."
  @spec unavailable(keyword()) :: t()
  def unavailable(fields \\ []),
    do: struct(%__MODULE__{registry: :unavailable, tiers: Defaults.tiers()}, fields)
end

defmodule Lagrange.Engine.Profiles.Resolved do
  @moduledoc """
  What `Lagrange.Engine.Profiles.resolve/2` answers.

    * `profile` -- the merged profile, before the rung and the cap;
    * `tier`, `effort`, `rung` -- the attempt's rung, clamped;
    * `model`, `provider`, `backend`, `fallback_model` -- the tiers' bindings;
    * `max_turns`, `tools`, `platform_tools`, `budget_usd` -- the launch's;
    * `fast_output` -- whether the plan's cap grants fast output
      (`model-access/FR-077`);
    * `run_budget_usd` -- the run's budget, the profile's clamped by the
      plan's cap, else the shipped default;
    * `provenance` -- field name => `%Source{}`;
    * `registry` -- the context's, so the manifest can say it was
      unavailable;
    * `refusal` -- `{:no_resident_provider, details}` when no binding in
      the residency is left (`model-access/FR-064`), else `nil`.
  """
  @moduledoc tier: :internal

  defstruct [
    :subject,
    :profile,
    :tier,
    :fallback_tier,
    :effort,
    :rung,
    :model,
    :provider,
    :fallback_model,
    :max_turns,
    :tools,
    :platform_tools,
    :budget_usd,
    :run_budget_usd,
    attempt: 1,
    fast_output: false,
    backend: :delegated_cli,
    provenance: %{},
    registry: :ok,
    refusal: nil
  ]

  @type t :: %__MODULE__{}
end
