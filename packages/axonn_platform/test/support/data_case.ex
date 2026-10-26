defmodule Axonn.Platform.DataCase do
  use Boundary, top_level?: true, check: [in: false, out: false]
  @moduledoc "The package's data case over the test kit core (`testing/FR-024`, `testing/FR-030`)."

  use AxonnTestKit.DataCase,
    repo: Axonn.Platform.TestRepo,
    context: {Axonn.TestKit.Context, :build},
    imports: false

  using do
    quote do
      alias Axonn.Platform.TestRepo, as: Repo
      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import Axonn.Platform.DataCase
    end
  end
end
