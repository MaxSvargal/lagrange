defmodule Lagrange.Observability.DataCase do
  @moduledoc "The package's data case over the test kit core (`testing/FR-024`, `testing/FR-030`)."

  use LagrangeTestKit.DataCase,
    repo: Lagrange.Platform.TestRepo,
    context: {Lagrange.TestKit.Context, :build},
    imports: false

  using do
    quote do
      alias Lagrange.Platform.TestRepo, as: Repo
    end
  end
end
