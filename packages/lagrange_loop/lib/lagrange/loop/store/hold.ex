defmodule Lagrange.Loop.Store.Hold do
  @moduledoc """
  A hold on starts (`coding-loop/FR-011`, used by the watch of
  `coding-loop/FR-016`): its target (`all`, `loop:<id>`, `change:<name>`,
  placed on spend by `coding-loop/FR-282`, `breaker:<change>` or `stream:<name>`, `coding-loop/FR-031`,
  `lane:`, `entry:` or `draft:`, `coding-loop/FR-906`), its reason, who set it and what lifts it,
  the time until which it holds and the name of the check that lifts a machine hold (`coding-loop/FR-1958`),
  and the event it waits for, the act after its lift and the event's value last read (`coding-loop/FR-906`).
  """
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  postgres do
    table("holds")
    repo(Lagrange.Loop.Repo)
    migration_defaults(until: "fragment(\"now() + interval '7 days'\")")

    custom_indexes do
      index([:repo_root, :target],
        name: "holds_repo_root_target_open_index",
        where: "lifted_at IS NULL"
      )

      index([:lifted_at], name: "holds_lifted_at_index", where: "lifted_at IS NOT NULL")
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every hold on the machine.")
    end

    create :place do
      description("Places a hold on a target.")
      accept([:repo_root, :repo, :target, :reason, :by, :lifts, :until, :check, :event, :act])
      change(Lagrange.Loop.Store.Hold.Bound)
    end

    destroy :destroy do
      description("Removes a hold lifted long ago (`coding-loop/FR-10236`).")
      primary?(true)
    end

    update :lift do
      description("Lifts a hold.")
      accept([:lifted_by])
      change(set_attribute(:lifted_at, &DateTime.utc_now/0))
    end

    update :read_event do
      description("Records the value last read for the hold's event.")
      accept([:event_value])
    end

    read :active do
      description("The holds not yet lifted, oldest first.")
      filter(expr(is_nil(lifted_at)))
      prepare(build(sort: [inserted_at: :asc]))
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:repo_root, :string, public?: true)
    attribute(:repo, :string, public?: true)
    attribute(:target, :string, allow_nil?: false, public?: true)
    attribute(:reason, :string, allow_nil?: false, public?: true)
    attribute(:by, :string, allow_nil?: false, public?: true)
    attribute(:lifts, :string, allow_nil?: false, default: "resume", public?: true)
    attribute(:until, :utc_datetime_usec, allow_nil?: false, public?: true)
    attribute(:check, :string, public?: true)
    attribute(:event, :string, public?: true)
    attribute(:act, :string, public?: true)
    attribute(:event_value, :string, public?: true)
    attribute(:lifted_by, :string, public?: true)
    attribute(:lifted_at, :utc_datetime_usec, public?: true)
    create_timestamp(:inserted_at)
  end
end
