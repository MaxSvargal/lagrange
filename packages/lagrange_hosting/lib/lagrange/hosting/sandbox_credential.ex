defmodule Lagrange.Hosting.SandboxCredential do
  @moduledoc """
  the product's binding of `AshSandbox.SandboxCredentialTemplate`.

  `secret` is `sensitive? true` in the template, which is what keeps it out of
  inspect output and error messages.
  """
  use AshSandbox.SandboxCredentialTemplate,
    extensions: [Lagrange.Resource],
    data_layer: AshPostgres.DataLayer,
    domain: Lagrange.Hosting,
    repo: Application.compile_env!(:lagrange_resource, :repo),
    table: "hosting_credentials",
    sandbox_resource: Lagrange.Hosting.SandboxRecord

  tenant_isolation do
    isolated?(:by_check)
    reason("every actor is forbidden; only provisioning reads it, without authorization")
  end
end
