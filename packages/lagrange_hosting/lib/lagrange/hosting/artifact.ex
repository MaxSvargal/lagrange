defmodule Lagrange.Hosting.Artifact do
  @moduledoc """
  One built application at one commit of one environment's workspace.

  The artifact is the commit: `source_commit_sha` is the whole payload reference.

  There is no update or destroy action: immutability here is the absence of a
  write path rather than a policy that could be widened or bypassed.

  `migration_versions` defaults to an empty list instead of being nullable, so
  "no migrations" and "unrecorded" cannot be confused; rollback reads it to
  decide how many steps to unwind.

  Owner-scoped through `Lagrange.Hosting.OwnerCheck`, like every sibling.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("hosting_artifacts")

    custom_indexes do
      index([:owner_ref, :id], name: "hosting_artifacts_owner_ref_id_index", concurrently: true)
    end
  end

  policies do
    # ⚠️ These rows are not schema-isolated, so this filter is the only boundary between
    # two owners.
    policy always() do
      authorize_if(Lagrange.Hosting.OwnerCheck)
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:owner_ref)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :owner_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :project_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :source_environment_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :source_commit_sha, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :tree_sha, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :migration_versions, {:array, :integer} do
      allow_nil?(false)
      public?(true)
      default([])
    end

    attribute :built_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&DateTime.utc_now/0)
    end

    attribute :built_by_ref, :uuid do
      public?(true)
    end
  end

  actions do
    read :read do
      description("Every artifact the actor owns.")
      primary?(true)
    end

    create :build do
      description("""
      Records an artifact for one commit of one environment's workspace. The
      commit and the tree are supplied rather than derived, because the caller
      is the workspace session that just read them and re-reading them here
      would be a second answer to a question already settled.
      """)

      accept([:owner_ref, :built_by_ref])

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      argument :source_environment_ref, :uuid do
        allow_nil?(false)
      end

      argument :commit_sha, :string do
        allow_nil?(false)
      end

      argument :tree_sha, :string do
        allow_nil?(false)
      end

      argument :migration_versions, {:array, :integer} do
        allow_nil?(false)
      end

      change(set_attribute(:project_ref, arg(:project_ref)))
      change(set_attribute(:source_environment_ref, arg(:source_environment_ref)))
      change(set_attribute(:source_commit_sha, arg(:commit_sha)))
      change(set_attribute(:tree_sha, arg(:tree_sha)))
      change(set_attribute(:migration_versions, arg(:migration_versions)))
    end

    read :for_project do
      description("""
      Every artifact built for one project, newest first. This is how a publish
      answers "has this commit already been built" without a second definition
      of what an artifact for a project is.
      """)

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_ref == ^arg(:project_ref)))
      prepare(build(sort: [built_at: :desc]))
    end
  end
end
