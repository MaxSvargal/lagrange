defmodule Lagrange.Hosting.Project do
  @moduledoc """
  the product's binding of `AshSandbox.ProjectTemplate`.

  The host declares data layer, repo, table, and domain; the library owns the
  attributes and semantics.

  The tenant link is declared here, not in the library: `owner_ref` is an
  opaque **value** in `ash_sandbox`, not a foreign key. The host is what knows
  the value is a tenant id, so the host is what declares the relationship. That
  split is why `ash_sandbox` compiles with no tenant concept present.

  Placement, and what it costs: these rows live in the platform database, not
  a tenant schema, so capacity and orphan queries enumerate projects across
  all tenants, and reconciliation has no tenant context until after a record
  is found. The consequence is that these rows are **not schema-isolated**,
  so tenant isolation for them rests on policy rather than on placement,
  which is why the policies here are load-bearing rather than defensive.
  """
  use AshSandbox.ProjectTemplate,
    extensions: [Lagrange.Resource],
    data_layer: AshPostgres.DataLayer,
    domain: Lagrange.Hosting,
    repo: Application.compile_env!(:lagrange_resource, :repo),
    table: "hosting_projects"

  tenant_isolation do
    isolated?(:by_check)
    reason("the template's owner check compares owner_ref with the actor's")
  end

  tenant_content do
    key(:owner_ref)
  end

  postgres do
    custom_indexes do
      index([:owner_ref, :id], name: "hosting_projects_owner_ref_id_index", concurrently: true)
    end
  end

  attributes do
    attribute(:archived_at, :utc_datetime_usec, public?: true)
    attribute(:deleted_at, :utc_datetime_usec, public?: true)
  end

  actions do
    read :listed do
      description("Projects the studio lists: neither archived nor deleted (`studio/FR-590`).")
      filter(expr(is_nil(archived_at) and is_nil(deleted_at)))
      prepare(build(sort: [inserted_at: :asc]))
    end

    read :archived do
      description(
        "Archived projects that are not deleted, newest archive first (`studio/FR-591`)."
      )

      filter(expr(not is_nil(archived_at) and is_nil(deleted_at)))
      prepare(build(sort: [archived_at: :desc]))
    end

    update :archive do
      description("Takes the project out of the studio's lists; nothing is deleted.")
      accept([])
      change(set_attribute(:archived_at, &DateTime.utc_now/0))
    end

    update :unarchive do
      description("Returns an archived project to the studio's lists.")
      accept([])
      change(set_attribute(:archived_at, nil))
    end

    update :soft_delete do
      description("""
      Marks the project deleted for good (`studio/FR-592`). The row stays so
      what references it still resolves, under a name suffixed with its id so
      the owner can reuse the name; the product port's `delete_project/2` releases
      what it owns.
      """)

      accept([])
      change(set_attribute(:deleted_at, &DateTime.utc_now/0))
      change(atomic_update(:name, expr(name <> " #" <> type(id, :string))))
    end
  end
end
