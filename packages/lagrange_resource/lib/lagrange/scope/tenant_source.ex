defmodule Lagrange.Scope.TenantSource do
  @moduledoc """
  Where `Lagrange.Scope` reads a tenant from (`platform/FR-004`), named by
  `config :lagrange_resource, :tenant_source`. A tenant is any struct with an
  `id` and an `Ash.ToTenant` implementation.
  """
  @moduledoc tier: :extension

  @type state :: :active | :provisioning | :suspended | :offboarding

  @doc "The tenant with this id, read fresh."
  @callback fetch(id :: String.t()) :: {:ok, struct()} | :error

  @doc "The tenant's lifecycle state: `:active` gets a scope, `:suspended` a read-only one (`platform/FR-246`)."
  @callback state(tenant :: struct()) :: state()
end
