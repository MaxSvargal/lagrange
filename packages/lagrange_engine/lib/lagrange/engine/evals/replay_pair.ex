defmodule Lagrange.Engine.Evals.ReplayPair do
  @moduledoc """
  One golden set item's two runs in a replay (`agents/FR-284`):
  `run_a` on the replay's arm A (control), `run_b` on arm B, and the
  operator's preference between them, `a`, `b`, `same` or `both_bad`.

  Platform records in the house tenant: operators read them; only an
  operator granted `configures_agents?` opens one, and any operator records
  a preference (`admin-console/FR-031`), audited.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_engine,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("engine_eval_replay_pairs")

    references do
      reference(:replay, on_delete: :delete)
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(Lagrange.Resource.Checks.ActorIsOperator)
    end

    policy action(:open) do
      forbid_unless(Lagrange.Resource.Checks.ActorIsOperator)
      authorize_if(actor_attribute_equals(:configures_agents?, true))
    end

    policy action(:prefer) do
      authorize_if(Lagrange.Resource.Checks.ActorIsOperator)
    end
  end

  tenant_isolation do
    isolated?(false)
    reason("belongs to a replay, whose runs are the house tenant's; operators only")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :item_key, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :run_a_id, :uuid do
      allow_nil?(true)
      public?(true)
    end

    attribute :run_b_id, :uuid do
      allow_nil?(true)
      public?(true)
    end

    attribute :preference, :atom do
      allow_nil?(true)
      public?(true)
      constraints(one_of: [:a, :b, :same, :both_bad])
    end

    attribute :preferred_by_id, :uuid do
      allow_nil?(true)
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :replay, Lagrange.Engine.Evals.Replay do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every pair of every replay, for operators.")
    end

    read :for_replay do
      description("A replay's pairs, by item key.")
      argument(:replay_id, :uuid, allow_nil?: false)
      filter(expr(replay_id == ^arg(:replay_id)))
      prepare(build(sort: [item_key: :asc]))
    end

    create :open do
      description(
        "Opens an item's pair, or finds the one already open; its runs are set as they start."
      )

      accept([:replay_id, :item_key, :run_a_id, :run_b_id])
      upsert?(true)
      upsert_identity(:one_pair_per_item)
      upsert_fields([:run_a_id, :run_b_id])
    end

    update :prefer do
      description("Records which of the pair an operator prefers.")
      require_atomic?(false)
      accept([:preference])
      argument(:reason, :string, allow_nil?: true)

      change(fn changeset, %{actor: actor} ->
        changeset =
          if Lagrange.Resource.operator?(actor),
            do: Ash.Changeset.force_change_attribute(changeset, :preferred_by_id, actor.id),
            else: changeset

        Ash.Changeset.set_context(changeset, %{
          operator_reason:
            "replay preference: #{Ash.Changeset.get_attribute(changeset, :preference)}"
        })
      end)

      validate(present(:preference))
      change(Lagrange.Resource.Changes.Audit)
    end
  end

  identities do
    identity(:one_pair_per_item, [:replay_id, :item_key])
  end
end
