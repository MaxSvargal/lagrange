defmodule Axonn.Engine.Test.DataCase do
  @moduledoc """
  The data case of the engine's tests that read its resources directly: a
  sandbox connection on the platform's test repo, every engine port bound to
  its fake but tenants and projects, which are the platform's rows, and the
  records `given:` names (`testing/FR-024`).
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      alias Axonn.Platform.TestRepo, as: Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import Axonn.Platform.DataCase, only: [errors_on: 1]
      import Axonn.TestKit.Config, only: [with_config: 2]
    end
  end

  setup tags do
    Axonn.Platform.DataCase.setup_sandbox(tags)
    Axonn.TestKit.IdleDb.track(tags)
    :ok = Axonn.Engine.Test.bind_fakes()
    :ok = Axonn.Engine.Test.bind(Axonn.Engine.Tenants, Axonn.Engine.Test.PlatformTenants)
    :ok = Axonn.Engine.Test.bind(Axonn.Engine.Workspace, Axonn.Engine.Test.PlatformWorkspace)
    {:ok, Axonn.TestKit.Context.build(tags)}
  end
end
