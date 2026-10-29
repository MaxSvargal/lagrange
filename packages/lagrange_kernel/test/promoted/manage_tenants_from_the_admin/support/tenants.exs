defmodule Lagrange.Promoted.ManageTenantsFromTheAdmin.ManageTenants.Support do
  @moduledoc """
  What every grader in this change shares: an operator made the way a
  deployment makes one, stepped up for the sensitive actions, and the audit
  trail it leaves.

  An operator is created by `Lagrange.Operators.Commands.create/1` and enrolled
  by spending the printed link's token with `:enroll`, as the enrollment form
  does. Its TOTP secret is derived from its email, so a grader computes codes
  without a browser. Codes are single use: enrollment spends the previous step's
  (offset -1), `stepped_up!/1` the current one (offset 0), and a sign-in on
  the admin's form the next one (offset 1).
  """
  import ExUnit.Assertions

  require Ash.Query

  @password "a long enough operator password"

  def password, do: @password

  @doc """
  `setup` callback: operator password sign-in and enrollment are on for the
  test, as a deployment that has operators turns them on, and back as they
  were after it.
  """
  def operator_auth(_context) do
    LagrangeTestKit.State.global_config(:lagrange_platform, operator_password_auth?: true)

    :ok
  end

  def secret_for(email), do: :crypto.hash(:sha, "manage tenants totp " <> to_string(email))

  def code(email, offset \\ 0),
    do:
      NimbleTOTP.verification_code(secret_for(email), time: System.os_time(:second) + offset * 30)

  @doc "An enrolled, enabled operator."
  def operator!(email \\ "operator-#{System.unique_integer([:positive])}@example.test") do
    assert {:ok, line} = Lagrange.Operators.Commands.create(email)
    [link] = Regex.run(~r{https?://\S+}, line)
    %{"token" => token} = link |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
    {:ok, operator} = Lagrange.Operators.get_operator_by_email(email, authorize?: false)

    assert {:ok, operator} =
             operator
             |> Ash.Changeset.for_update(:enroll, %{
               token: token,
               password: @password,
               totp_secret: secret_for(email),
               totp_code: code(email, -1)
             })
             |> Ash.update()

    operator
  end

  @doc "An operator that confirmed a code just now (`operators/FR-008`)."
  def stepped_up!(operator \\ operator!()) do
    assert {:ok, operator} =
             Lagrange.Operators.confirm_second_factor(operator, code(operator.email))

    operator
  end

  @doc "The platform's lifecycle actor, which carries no reason."
  def system_actor, do: Lagrange.Platform.TestSupport.Generators.Accounts.platform_admin()

  def tenant!(tenant), do: Ash.get!(Lagrange.Tenancy.Tenant, tenant.id, authorize?: false)

  @doc "The audit events recorded against `tenant_id`, oldest first."
  def audit_for(tenant_id) do
    Lagrange.Operators.AuditEvent
    |> Ash.Query.filter(tenant_id == ^tenant_id)
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!(authorize?: false)
  end
end
