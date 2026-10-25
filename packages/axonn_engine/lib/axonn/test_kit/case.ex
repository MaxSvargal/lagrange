if Mix.env() == :test do
  defmodule Axonn.Engine.Test.Case do
    @moduledoc """
    The case template of a test of a pipeline (`agents/FR-445`): the app's
    sandbox through `Axonn.Engine.Test.Glue`, every engine port bound to its
    fake for the test, and a `tenant`, its `scope` and a `project` in the
    context.
    """
    @moduledoc tier: :internal
    use ExUnit.CaseTemplate

    alias Axonn.Engine.Test.Glue

    using do
      quote do
        import Axonn.Engine.Test
        import Axonn.Engine.Test.Race
      end
    end

    setup tags do
      glue = Glue.impl()
      _sandbox = glue.sandbox(tags)
      :ok = Axonn.Engine.Test.bind_fakes()
      {tenant, scope} = glue.tenant()
      :ok = Axonn.Engine.Test.put_tenant(tenant)
      project = glue.project(tenant.id)
      :ok = Axonn.Engine.Test.home(project)
      %{tenant: tenant, scope: scope, project: project}
    end
  end
end
