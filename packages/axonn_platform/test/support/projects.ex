defmodule Axonn.Platform.TestSupport.Projects do
  @moduledoc "Host projects for the platform's tests: rows of the standalone project resource."

  def project(opts) do
    opts = Map.new(opts)

    Axonn.Platform.Standalone.Project
    |> Ash.Changeset.for_create(:create, Map.take(opts, [:owner_ref, :name]), authorize?: false)
    |> Ash.create!()
  end
end
