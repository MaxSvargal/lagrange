defmodule Lagrange.Loop.Store.Item do
  @moduledoc """
  An inbox item (`coding-loop/FR-037`) with its addressee
  (`coding-loop/FR-054`): a question, a notice or a digest, its change
  and task, its reason, its evidence and the key that keeps it single.
  An item holds the decision on it (`coding-loop/FR-206`): the answer,
  the person, surface and session that gave it, and when. A run's ask and
  a draft's approval have no row of their own, so their decision is held
  by an item whose `target` names them, which no inbox listing shows.
  Its `severity` is `critical` for a key of a class that stops the flow
  (`coding-loop/FR-10301`).
  """
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  @critical "^(pin|land_ratio|stall|tick-step|hold-expired|boot|" <>
              "alert:(stuck|idle|delivery:lag|health-check)):"

  postgres do
    table("items")
    repo(Lagrange.Loop.Repo)
    identity_wheres_to_sql(open_target: "closed_at IS NULL")

    custom_indexes do
      index([:repo_root, :inserted_at],
        name: "items_repo_root_open_index",
        where: "closed_at IS NULL"
      )

      index([:repo_root, :key], name: "items_repo_root_key_index")
      index([:closed_at], name: "items_closed_at_index", where: "closed_at IS NOT NULL")
    end
  end

  identities do
    identity(:open_target, [:repo_root, :target], where: expr(is_nil(closed_at)))
  end

  actions do
    read :read do
      primary?(true)
      description("Every inbox item on the machine.")
    end

    create :open do
      description("Opens an item.")
      accept([:repo_root, :kind, :addressee, :change, :task, :reason, :evidence, :key, :data])
      validate(Lagrange.Loop.Store.OutsideRehearsal)
    end

    create :hold do
      description(
        "Opens the item that holds the decision on a run's ask or a draft's approval, or returns the open one."
      )

      accept([:repo_root, :kind, :addressee, :change, :task, :reason, :target])
      upsert?(true)
      upsert_identity(:open_target)
      upsert_fields([:target])
    end

    destroy :destroy do
      description("Removes an item a rehearsal left behind (`coding-loop/FR-379`).")
      primary?(true)
    end

    update :close do
      description("Closes an item.")
      change(set_attribute(:closed_at, &DateTime.utc_now/0))
    end

    update :expire do
      description("Closes an item past its retention as `expired`.")
      change(set_attribute(:closed_at, &DateTime.utc_now/0))
      change(set_attribute(:closed_as, "expired"))
    end

    update :clear do
      description("Closes an item whose condition is over as `cleared`.")
      change(set_attribute(:closed_at, &DateTime.utc_now/0))
      change(set_attribute(:closed_as, "cleared"))
    end

    update :seen do
      description("Counts one more raise of an open item in `seen` and `last_seen_at`.")
      accept([:reason])
      change(atomic_update(:seen, expr(seen + 1)))
      change(set_attribute(:last_seen_at, &DateTime.utc_now/0))
    end

    update :revise do
      description("Rewrites the reason of an open item that still holds.")
      accept([:reason])
    end

    update :fold do
      description(
        "Folds one more raise of an ask into its open item (`coding-loop/FR-363`): its reason and count."
      )

      accept([:reason, :data])
    end

    update :decide do
      description("Records the winning decision on an item, with who gave it and when.")
      accept([:decision, :decided_by, :decided_surface, :decided_session])
      change(set_attribute(:decided_at, &DateTime.utc_now/0))
    end

    update :settle do
      description("Records a decision on an item and closes it (`coding-loop/FR-12432`).")
      accept([:decision, :decided_by, :decided_surface, :decided_session])
      change(set_attribute(:decided_at, &DateTime.utc_now/0))
      change(set_attribute(:closed_at, &DateTime.utc_now/0))
    end

    update :undecide do
      description("Clears a decision whose effect failed, so the item waits again.")
      require_atomic?(false)

      change(fn changeset, _context ->
        Enum.reduce(
          [:decision, :decided_by, :decided_surface, :decided_session, :decided_at],
          changeset,
          &Ash.Changeset.force_change_attribute(&2, &1, nil)
        )
      end)
    end

    update :escalate do
      description("Addresses an undecided item to the person.")
      change(set_attribute(:addressee, "person"))
    end

    read :in_repo do
      description("The open inbox items of one repository, oldest first.")
      argument(:repo_root, :string, allow_nil?: false)

      filter(expr(repo_root == ^arg(:repo_root) and is_nil(closed_at) and is_nil(target)))

      prepare(build(sort: [inserted_at: :asc], load: [:severity]))
    end

    read :keyed do
      description("The items of one repository with a key, open or closed.")
      argument(:repo_root, :string, allow_nil?: false)
      argument(:key, :string, allow_nil?: false)
      filter(expr(repo_root == ^arg(:repo_root) and key == ^arg(:key)))
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:repo_root, :string, allow_nil?: false, public?: true)
    attribute(:kind, :string, allow_nil?: false, public?: true)
    attribute(:addressee, :string, allow_nil?: false, public?: true)
    attribute(:change, :string, public?: true)
    attribute(:task, :string, public?: true)
    attribute(:reason, :string, allow_nil?: false, public?: true)
    attribute(:evidence, :string, public?: true)
    attribute(:key, :string, public?: true)
    attribute(:data, :map, allow_nil?: false, default: %{}, public?: true)
    attribute(:target, :string, public?: true)
    attribute(:decision, :string, public?: true, constraints: [trim?: false])
    attribute(:decided_by, :string, public?: true)
    attribute(:decided_surface, :string, public?: true)
    attribute(:decided_session, :string, public?: true)
    attribute(:decided_at, :utc_datetime_usec, public?: true)
    attribute(:closed_at, :utc_datetime_usec, public?: true)
    attribute(:closed_as, :string, public?: true)
    attribute(:seen, :integer, allow_nil?: false, default: 1, public?: true)
    attribute(:last_seen_at, :utc_datetime_usec, public?: true)
    create_timestamp(:inserted_at)
  end

  calculations do
    calculate(
      :severity,
      :string,
      expr(if fragment("? ~ ?", key, ^@critical), do: "critical", else: "normal"),
      public?: true,
      description: "`critical` for a class that stops the flow, else `normal`."
    )
  end

  @doc "The key pattern of the flow-stopping classes."
  @spec critical() :: String.t()
  def critical, do: @critical
end
