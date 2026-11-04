defmodule Lagrange.Hosting.SandboxRecord do
  @moduledoc """
  the product's binding of `AshSandbox.RegistryTemplate`.

  The registry row — **not** the running thing itself, which is exactly why
  reconciliation exists. The mechanism reports actual state through
  `status/1`; this records what the platform believes. When the two disagree,
  reconciliation is what notices.
  """
  @moduledoc tier: :public
  use AshSandbox.RegistryTemplate,
    data_layer: AshPostgres.DataLayer,
    domain: Lagrange.Hosting,
    repo: Application.compile_env!(:lagrange_kernel, :repo),
    table: "hosting_records",
    extensions: [Lagrange.Resource]

  tenant_isolation do
    isolated?(:by_check)
    reason("the template's owner check compares owner_ref with the actor's")
  end

  tenant_content do
    key(:owner_ref)
  end

  postgres do
    custom_indexes do
      index([:owner_ref, :id], name: "hosting_records_owner_ref_id_index", concurrently: true)
    end
  end
end
