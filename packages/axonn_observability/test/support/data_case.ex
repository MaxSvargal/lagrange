defmodule Axonn.Observability.DataCase do
  @moduledoc "The package's data case over the test kit core (`testing/FR-024`, `testing/FR-030`)."

  use AxonnTestKit.DataCase,
    repo: Axonn.Platform.TestRepo,
    context: {Axonn.TestKit.Context, :build},
    imports: false

  using do
    quote do
      alias Axonn.Platform.TestRepo, as: Repo
    end
  end
end
