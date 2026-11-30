defmodule Lagrange.Platform.KernelDomainsSuite do
  @moduledoc "`verification/FR-1233`, `verification/FR-1236`: kernel's accounts and tenancy domains under the derived suites."
  use Lagrange.Examples.Domain,
    domain: Lagrange.Tenancy,
    product: Lagrange.Platform.Test.SandboxedExamples,
    derive: [:constraints, :identities, :read_back],
    lock: "test/derived.lock",
    skip: [
      {{Lagrange.Tenancy.Tenant, :rename},
       "renames the tenant row itself, a tenant the member of the scope does not belong to"}
    ]
end

defmodule Lagrange.Platform.KernelAccessTest do
  @moduledoc """
  `verification/FR-1234`: kernel's tenancy actions against every actor kind, pinned.
  `Lagrange.Tenancy.Tenant` stays out: its `house?` identity is a boolean, which
  the seeding of a cell's rows cannot make unique.
  """
  use ExUnit.Case, async: true

  setup tags do
    Lagrange.Platform.DataCase.setup_sandbox(tags)
    :ok
  end

  use Lagrange.Examples.Matrix,
    domain: Lagrange.Tenancy,
    resources: [Lagrange.Tenancy.ExportRun, Lagrange.Tenancy.ExportDownload],
    product: Lagrange.Platform.Test.SandboxedExamples,
    file: "test/access.matrix"
end
