defmodule Lagrange.Accounts.TenantLifecycle do
  @moduledoc """
  Accounts' part of a tenant's lifecycle (`platform/FR-013`): at
  `finalize_offboarding`, every grant in the organization is ended through
  `:withdraw`, so each ending is published to open sessions and audited in
  `Lagrange.Accounts.Event`. A bulk destroy or a cascading foreign key would lose
  both.

  It runs at finalizing, not at `:offboard`: a session stopped during
  offboarding hears `:tenant_offboarding`, not `:membership_withdrawn`. It is
  configured before `Lagrange.Metering.TenantLifecycle`, so sessions are told
  before the rows they read are scrubbed. A failure refuses the step, so the
  tenant row survives and the teardown is retryable.
  """
  @behaviour Lagrange.Tenancy.Lifecycle

  alias Lagrange.Accounts

  @impl true
  def offboarded(tenant, opts) do
    tenant.id
    |> Accounts.memberships_in!(authorize?: false)
    |> Enum.each(
      &(:ok = Accounts.withdraw_membership!(&1, actor: opts[:actor], authorize?: false))
    )
  rescue
    error ->
      {:refuse, "could not withdraw the organization's memberships: #{inspect(error)}"}
  end
end
