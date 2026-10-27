defmodule Lagrange.Engine.ProjectPlan do
  @moduledoc """
  A project's plan, kept as revisions (`agents/FR-271`): one row per
  revision, each holding the whole plan, a number one above the project's
  previous revision, a digest of its content, the run that made it and its
  reason. A revision is never changed once written; nothing here updates.

  The plan belongs to the project, so a later request in the same project
  starts from the project's latest revision (`:latest`).

  `:revise` normalises the content (`ProjectPlan.Shape`), and writes nothing
  when the digest equals the project's latest: it answers the latest instead,
  so the run points at it. The drop list of the normaliser is kept with the
  revision (`agents/FR-266/S3`).

  Isolated as `Lagrange.Engine.Thread` is: `tenant_id` is an attribute and every
  policy compares it with the scope's tenant; a create must name a project
  the tenant owns.
  """
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess],
    authorizers: [Ash.Policy.Authorizer]

  @project Lagrange.Engine.Workspace.project()

  # The revision reasons, declared here once (`agents/FR-271`, `agents/FR-274`).
  @reasons [:drafted, :answered, :chosen_design, :pages_changed, :sentence_added]

  @doc """
  The plan after a stage's `plan_changes`, and the changes dropped with why
  (`agents/FR-287`). Pure.
  """
  @spec apply_changes(map() | nil, term()) :: {map(), [map()]}
  defdelegate apply_changes(content, changes),
    to: Lagrange.Engine.ProjectPlan.Changes,
    as: :apply_all

  @doc "The closed vocabulary of revision reasons."
  @spec reasons() :: [atom()]
  def reasons, do: @reasons

  postgres do
    table("project_plans")

    custom_indexes do
      index([:tenant_id, :id], name: "project_plans_tenant_id_id_index", concurrently: true)
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    # The project's owner is persisted, so a check reads it: comparing the
    # input `tenant_id` with the scope says nothing about the project.
    policy action_type(:create) do
      authorize_if(
        {Lagrange.Scope.Checks.OwnsParent,
         parent: @project, attribute: :project_id, owner: :owner_ref}
      )
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :revision, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 1)
    end

    # The whole plan, as `ProjectPlan.Shape.normalise/1` returns it.
    attribute :content, :map do
      allow_nil?(false)
      public?(true)
    end

    # `ProjectPlan.Shape.digest/1` of `content`.
    attribute :digest, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :reason, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: @reasons)
    end

    # The run that wrote it. No foreign key: a run points at its plan, and a
    # plan outlives the run that made it.
    attribute(:run_id, :uuid, public?: true)

    # The items the normaliser left out, each with its part and why.
    attribute :dropped, {:array, :map} do
      allow_nil?(false)
      public?(true)
      default([])
    end

    # The settled brief fields the revision was made from: what the `settle`
    # pass compares the person's answers with (`agents/FR-267`).
    attribute(:basis, :map, public?: true)

    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :project, Lagrange.Engine.HostProject do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    read :read do
      description("Every plan revision the caller's tenant can see.")
      primary?(true)
    end

    read :latest do
      description("The project's latest plan revision, or nothing when it has no plan.")
      get?(true)

      argument :project_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_id == ^arg(:project_id)))
      prepare(build(sort: [revision: :desc], limit: 1))
    end

    read :history do
      description("Every revision of the project's plan, oldest first.")

      argument :project_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_id == ^arg(:project_id)))
      prepare(build(sort: [revision: :asc]))
    end

    create :revise do
      description("""
      Writes the next revision of a project's plan: normalises the content,
      numbers it one above the latest, and writes nothing when its digest
      equals the latest's, answering the latest instead.
      """)

      accept([:tenant_id, :project_id, :content, :reason, :run_id, :basis, :dropped])
      manual(Lagrange.Engine.ProjectPlan.Revise)
    end

    # Only `ProjectPlan.Revise` calls this, with the number and digest it
    # computed; the `:unique_revision` identity refuses a concurrent twin.
    create :write do
      description("""
      Inserts one numbered revision as given. Internal to `:revise`, which
      computes the number and the digest.
      """)

      accept([
        :tenant_id,
        :project_id,
        :revision,
        :content,
        :digest,
        :reason,
        :run_id,
        :dropped,
        :basis
      ])
    end
  end

  identities do
    identity(:unique_revision, [:project_id, :revision])
  end
end
