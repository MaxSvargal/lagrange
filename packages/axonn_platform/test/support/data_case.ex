defmodule Axonn.Platform.DataCase do
  @moduledoc """
  The data case of the package's tests (`testing/FR-024`, `testing/FR-030`):
  the framework core over `Axonn.Platform.TestRepo`.
  """

  use Axonn.TestKit.DataCase, repo: Axonn.Platform.TestRepo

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
