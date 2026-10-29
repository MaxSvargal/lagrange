defmodule Lagrange.Engine.Test.DataCase do
  @moduledoc """
  The data case of the engine's tests that read its resources directly
  (`testing/FR-024`, `testing/FR-030`): the framework core over the
  platform's test repo, every engine port bound to its fake but tenants and
  projects, which are the platform's rows.
  """

  use LagrangeTestKit.DataCase,
    repo: Lagrange.Platform.TestRepo,
    bind: {Lagrange.Engine.Test.DataCase, :bind_ports},
    context: {Lagrange.TestKit.Context, :build},
    imports: false

  using do
    quote do
      alias Lagrange.Platform.TestRepo, as: Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import Lagrange.Engine.Test.DataCase, only: [errors_on: 1]
      import LagrangeTestKit.Config, only: [with_config: 2]
      import LagrangeTestKit.Env, only: [with_env: 1]
    end
  end

  @doc false
  def bind_ports(_tags) do
    :ok = Lagrange.Engine.Test.bind_fakes()
    :ok = Lagrange.Engine.Test.bind(Lagrange.Engine.Tenants, Lagrange.Engine.Test.PlatformTenants)

    :ok =
      Lagrange.Engine.Test.bind(Lagrange.Engine.Workspace, Lagrange.Engine.Test.PlatformWorkspace)
  end
end
