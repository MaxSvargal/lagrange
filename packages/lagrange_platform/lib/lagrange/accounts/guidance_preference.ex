defmodule Lagrange.Accounts.GuidancePreference do
  @moduledoc """
  One person's answer to "open this kind of guide for me" (`accounts/FR-037`).

  No row means the kind opens: a missing row and a row that is not muted are
  the same answer. The row names no organization, so the answer holds in
  every organization the person belongs to.

  No operator bypass, on purpose: nobody reads or writes another person's
  preferences.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  @doc "The kinds of guide a person can switch off, in the order the product declares them."
  @spec kinds() :: [atom()]
  def kinds, do: Lagrange.Product.Declaration.kinds()

  postgres do
    table("guidance_preferences")

    references do
      reference(:user, on_delete: :delete)
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(user_id == ^actor(:id)))
    end

    policy action_type(:create) do
      authorize_if(relating_to_actor(:user))
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "a guidance preference is the person's across every organization they " <>
        "belong to: the row names no tenant, and both policies filter on the " <>
        "acting person's own user_id"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :kind, :atom do
      allow_nil?(false)
      public?(true)
    end

    attribute :muted, :boolean do
      allow_nil?(false)
      default(false)
      public?(true)
    end
  end

  relationships do
    belongs_to :user, Lagrange.Accounts.User do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    create :set do
      description(
        "Records one person's answer for one kind of guide. Setting the same " <>
          "kind again updates that record rather than adding one."
      )

      accept([:user_id, :kind, :muted])

      upsert?(true)
      upsert_identity(:unique_kind)
      upsert_fields([:muted])
    end

    read :for_actor do
      description("Every guidance preference the acting person holds.")
      prepare(build(sort: [kind: :asc]))
    end
  end

  identities do
    identity(:unique_kind, [:user_id, :kind])
  end

  validations do
    validate({Lagrange.Accounts.Validations.Declared, field: :kind, among: :kinds})
  end
end
