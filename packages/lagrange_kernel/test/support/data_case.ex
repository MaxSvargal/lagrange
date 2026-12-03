defmodule Lagrange.Platform.DataCase do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc "The package's data case over the test kit core (`testing/FR-024`, `testing/FR-030`)."

  use LagrangeTestKit.DataCase,
    repo: {Lagrange.Platform.Config, :repo},
    context: {Lagrange.TestKit.Context, :build},
    imports: false

  using do
    quote do
      alias Lagrange.Platform.TestRepo, as: Repo
      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import Lagrange.Platform.DataCase
    end
  end
end
