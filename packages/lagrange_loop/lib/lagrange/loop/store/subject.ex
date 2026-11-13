defmodule Lagrange.Loop.Store.Subject do
  @moduledoc """
  A steerable subject of one repository (`coding-loop/FR-207`): `priority`,
  `limits` or `lanes`, its value, its `rev` and who set it when.
  """
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  postgres do
    table("subjects")
    repo(Lagrange.Loop.Repo)
  end

  actions do
    read :read do
      primary?(true)
      description("Every steerable subject on the machine.")
    end

    read :in_repo do
      description("The subjects of one repository.")
      argument(:repo_root, :string, allow_nil?: false)
      filter(expr(repo_root == ^arg(:repo_root)))
      prepare(build(sort: [subject: :asc]))
    end

    create :open do
      description("Records a subject at rev 0.")
      accept([:repo_root, :subject, :value, :person])
    end
  end

  attributes do
    attribute(:repo_root, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:subject, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:value, :string, public?: true)
    attribute(:rev, :integer, allow_nil?: false, default: 0, public?: true)
    attribute(:person, :string, public?: true)
    update_timestamp(:updated_at)
  end
end
