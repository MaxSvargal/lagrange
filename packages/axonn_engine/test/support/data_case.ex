defmodule Axonn.Engine.Test.DataCase do
  @moduledoc """
  The data case of the engine's tests that read its resources directly
  (`testing/FR-024`, `testing/FR-030`): the framework core over the
  platform's test repo, every engine port bound to its fake but tenants and
  projects, which are the platform's rows.
  """

  use Axonn.TestKit.DataCase,
    repo: Axonn.Platform.TestRepo,
    bind: {Axonn.Engine.Test.DataCase, :bind_ports},
    context: {Axonn.TestKit.Context, :build},
    imports: false

  using do
    quote do
      alias Axonn.Platform.TestRepo, as: Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import Axonn.Engine.Test.DataCase, only: [errors_on: 1]
      import Axonn.TestKit.Config, only: [with_config: 2]
      import Axonn.TestKit.Env, only: [with_env: 1]
    end
  end

  @doc false
  def bind_ports(_tags) do
    :ok = Axonn.Engine.Test.bind_fakes()
    :ok = Axonn.Engine.Test.bind(Axonn.Engine.Tenants, Axonn.Engine.Test.PlatformTenants)
    :ok = Axonn.Engine.Test.bind(Axonn.Engine.Workspace, Axonn.Engine.Test.PlatformWorkspace)
  end
end
