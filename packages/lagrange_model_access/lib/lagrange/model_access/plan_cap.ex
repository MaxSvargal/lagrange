defmodule Lagrange.ModelAccess.PlanCap do
  @moduledoc """
  One version of one plan's caps (`model-access/FR-029`): the highest tier
  and effort its tenants' launches may run at, an optional budget per
  stage and an optional budget per run, and whether its launches ask for
  fast output on a model that offers it (`model-access/FR-077`). A versioned
  row.

  The resolver clamps last, after every layer and the ladder. A plan with
  no row has no cap; the shipped seed (`Lagrange.ModelAccess.Seed`) writes one
  per plan that clamps nothing.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_model_access,
    domain: Lagrange.ModelAccess,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  alias Lagrange.Engine.Profiles.Changes

  postgres do
    table("model_plan_caps")
  end

  policies do
    policy action_type(:read) do
      authorize_if(Lagrange.Operators.Checks.ActorIsOperator)
    end

    policy action_type(:create) do
      forbid_unless(Lagrange.Operators.Checks.ActorIsOperator)
      authorize_if(actor_attribute_equals(:configures_agents?, true))
    end
  end

  tenant_isolation do
    isolated?(false)
    reason("one row per plan, the same for every tenant on it; operators only")
  end

  attributes do
    uuid_v7_primary_key(:id)

    # `Lagrange.Tenancy.Tenant.plan`'s values.
    attribute :plan, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: Lagrange.Tenancy.Plans.keys())
    end

    attribute :max_tier, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:fast, :balanced, :reasoning])
    end

    attribute :max_effort, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :stage_budget_usd, :decimal do
      allow_nil?(true)
      public?(true)
      constraints(min: 0)
    end

    # The most one run of the plan may spend, in USD. Nil leaves the
    # profile's value unclamped.
    attribute :run_budget_usd, :decimal do
      allow_nil?(true)
      public?(true)
      constraints(min: 0)
    end

    attribute :fast_output, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    attribute :version, :integer do
      allow_nil?(false)
      public?(true)
      writable?(false)
      constraints(min: 1)
    end

    attribute :note, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1)
    end

    attribute :author_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :digest, :string do
      allow_nil?(false)
      public?(true)
      writable?(false)
    end

    attribute :rolled_back_from, :integer do
      allow_nil?(true)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      primary?(true)
      description("Every version of every row, for operators.")
    end

    create :publish do
      description("Sets a plan's caps, as its next version.")

      accept([
        :plan,
        :max_tier,
        :max_effort,
        :stage_budget_usd,
        :run_budget_usd,
        :fast_output,
        :note,
        :author_id,
        :rolled_back_from
      ])

      change(Changes.Validate)

      change(
        {Changes.Version,
         key: [:plan],
         content: [:max_tier, :max_effort, :stage_budget_usd, :run_budget_usd, :fast_output]}
      )

      change(Lagrange.Operators.Changes.Audit)
    end

    read :current do
      description("The newest caps of every plan that has them.")

      filter(
        expr(
          not exists(
            Lagrange.ModelAccess.PlanCap,
            plan == parent(plan) and version > parent(version)
          )
        )
      )

      prepare(build(sort: [plan: :asc]))
    end

    read :history do
      description("Every version of every plan's caps, newest first.")
      prepare(build(sort: [plan: :asc, version: :desc]))
    end
  end

  identities do
    identity(:one_version_per_plan, [:plan, :version])
  end
end
