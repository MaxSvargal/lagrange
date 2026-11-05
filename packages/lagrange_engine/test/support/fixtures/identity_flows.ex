defmodule Lagrange.Engine.Test.IdentityFlows do
  @moduledoc """
  Two model-free flows that differ only in their identity options
  (`engine/FR-573`): `Undeclared` declares neither `conversation` nor
  `capacity`, `Declared` declares both `true`. Registered in
  `Lagrange.Engine.Test.Pipelines` only.
  """

  @doc false
  defmacro probe(name, declared?) do
    quote do
      use Lagrange.Engine.Flow

      pipeline_name(unquote(name))

      if unquote(declared?) do
        conversation(true)
        capacity(holds_tenant_slot?: true)
      end

      roles do
        role(:identity_noter,
          label: "Holding the run",
          description: "Holds the run open while the test drives it.",
          not_implemented: "a probe: tests drive its stages",
          shared?: true
        )
      end

      pipeline do
        stage(:identity_noter, next: :complete)
      end

      routes do
        route(unquote(name), start: :identity_noter)
      end
    end
  end
end

defmodule Lagrange.Engine.Test.IdentityFlows.Undeclared do
  @moduledoc "Declares no identity option (`engine/FR-573/S1`)."
  require Lagrange.Engine.Test.IdentityFlows
  Lagrange.Engine.Test.IdentityFlows.probe(:identity_undeclared, false)
end

defmodule Lagrange.Engine.Test.IdentityFlows.Declared do
  @moduledoc "Declares `conversation(true)` and a tenant slot (`engine/FR-573/S1`)."
  require Lagrange.Engine.Test.IdentityFlows
  Lagrange.Engine.Test.IdentityFlows.probe(:identity_declared, true)
end
