defmodule Lagrange.ModelAccess.ImageModel do
  @moduledoc """
  One version of one image model's catalogue row: whether it is offered, the
  sizes it makes, its USD prices per million tokens and the operator's markup
  (`model-access/FR-036`, `billing/FR-010`). Platform-wide and operator-edited,
  like `Lagrange.ModelAccess.Tier`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_model_access,
    domain: Lagrange.ModelAccess,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  alias Lagrange.Engine.Profiles.Changes

  @sizes [:"0.5K", :"1K", :"2K", :"4K"]

  @doc "Every image size a model may make, smallest first."
  @spec sizes() :: [atom()]
  def sizes, do: @sizes

  postgres do
    table("image_models")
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

    reason(
      "a platform-wide image model with its prices, the same for every tenant; operators only"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :model, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1)
    end

    attribute :label, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1)
    end

    attribute :enabled, :boolean do
      allow_nil?(false)
      public?(true)
      default(true)
    end

    attribute :sizes, {:array, :atom} do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, items: [one_of: @sizes])
    end

    attribute :input_usd_per_mtok, :decimal do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :output_text_usd_per_mtok, :decimal do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :output_image_usd_per_mtok, :decimal do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :markup, :decimal do
      allow_nil?(false)
      public?(true)
      default(Decimal.new(1))
      constraints(greater_than: 0)
    end

    attribute :version, :integer do
      allow_nil?(false)
      public?(true)
      writable?(false)
      constraints(min: 1)
    end

    attribute :note, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :author_id, :uuid do
      allow_nil?(true)
      public?(true)
    end

    attribute :digest, :string do
      allow_nil?(false)
      public?(true)
      writable?(false)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      primary?(true)
      description("Every version of every image model, for operators.")
    end

    create :publish do
      description("Publishes an image model's prices, sizes and markup as its next version.")

      accept([
        :model,
        :label,
        :enabled,
        :sizes,
        :input_usd_per_mtok,
        :output_text_usd_per_mtok,
        :output_image_usd_per_mtok,
        :markup,
        :note,
        :author_id
      ])

      change(
        {Changes.Version,
         key: [:model],
         content: [
           :label,
           :enabled,
           :sizes,
           :input_usd_per_mtok,
           :output_text_usd_per_mtok,
           :output_image_usd_per_mtok,
           :markup
         ]}
      )

      change(Lagrange.Operators.Changes.Audit)
    end

    read :current do
      description("The newest version of every image model.")

      filter(
        expr(
          not exists(
            Lagrange.ModelAccess.ImageModel,
            model == parent(model) and version > parent(version)
          )
        )
      )

      prepare(build(sort: [model: :asc]))
    end

    read :history do
      description("Every version of every image model, newest first.")
      prepare(build(sort: [model: :asc, version: :desc]))
    end
  end

  identities do
    identity(:one_version_per_model, [:model, :version])
  end
end
