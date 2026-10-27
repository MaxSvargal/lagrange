if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.Case do
    @moduledoc """
    The case template of a test of a pipeline (`engine/FR-445`): the app's
    sandbox through `Lagrange.Engine.Test.Glue`, every engine port bound to its
    fake for the test, and a `tenant`, its `scope` and a `project` in the
    context.
    """
    @moduledoc tier: :internal
    use ExUnit.CaseTemplate

    alias Lagrange.Engine.Test.Glue

    using do
      quote do
        import Lagrange.Engine.Test
        import Lagrange.Engine.Test.Race
      end
    end

    setup tags do
      glue = Glue.impl()
      _sandbox = glue.sandbox(tags)
      :ok = Lagrange.Engine.Test.bind_fakes()
      {tenant, scope} = glue.tenant()
      :ok = Lagrange.Engine.Test.put_tenant(tenant)
      project = glue.project(tenant.id)
      :ok = Lagrange.Engine.Test.home(project)
      %{tenant: tenant, scope: scope, project: project}
    end
  end
end
