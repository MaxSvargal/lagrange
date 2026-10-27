defmodule Lagrange.Accounts.InvitationResendOracleTest do
  @moduledoc """
  The oracle of `accounts/FR-023`, which the contract's grader samples one
  point of: over any sequence of resends, each aimed at one of the rows the
  address and organization have so far, exactly one invitation is pending
  afterwards, and it is the newest.

  Aiming at an older row is part of the sequence on purpose: a resend of a
  superseded row must be refused, or two links would be live at once.
  """
  use Lagrange.Platform.DataCase, async: true
  use ExUnitProperties

  require Ash.Query

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Operators
  alias Lagrange.Operators.Totp
  alias Lagrange.Platform.TestSupport.Generators

  @reason %{operator_reason: "the invitee lost the mail"}

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_platform, operator_password_auth?: true)
    %{operator: operator!()}
  end

  defp operator! do
    email = "operator-#{System.unique_integer([:positive])}@example.test"
    {:ok, operator} = Operators.create_operator(email, authorize?: false)
    {:ok, token} = Operators.enrollment_token(operator)
    secret = Totp.new_secret()

    {:ok, operator} =
      operator
      |> Ash.Changeset.for_update(:enroll, %{
        token: token,
        password: "operator-horse-battery-staple",
        totp_secret: secret,
        totp_code: NimbleTOTP.verification_code(secret, time: System.os_time(:second))
      })
      |> Ash.update()

    operator
  end

  defp rows(email, tenant_id) do
    Invitation
    |> Ash.Query.filter(email == ^email and tenant_id == ^tenant_id)
    |> Ash.read!(authorize?: false)
  end

  defp pending?(invitation) do
    is_nil(invitation.accepted_at) and
      DateTime.compare(invitation.expires_at, DateTime.utc_now()) == :gt
  end

  @tag subject: "Lagrange.Accounts.Invitation/after-sequence-resends-exactly-newest"
  property "after any sequence of resends, exactly the newest invitation is pending",
           %{operator: operator} do
    check all(aims <- list_of(integer(0..3), min_length: 1, max_length: 5), max_runs: 10) do
      tenant = Generators.Tenancy.active_tenant()
      email = "invitee-#{System.unique_integer([:positive])}@example.test"
      first = Accounts.invite!(email, tenant.id, authorize?: false)

      # `chain` is every row in the order it was created; `aim` picks one
      # counted from the newest, so 0 is the live link and the rest are older.
      chain =
        Enum.reduce(aims, [first], fn aim, chain ->
          target = Enum.at(Enum.reverse(chain), min(aim, length(chain) - 1))
          fresh = Ash.get!(Invitation, target.id, authorize?: false)

          case Accounts.resend_invitation(fresh, actor: operator, context: @reason) do
            {:ok, old} ->
              assert target.id == List.last(chain).id, "a superseded row was resent"
              chain ++ [Ash.get!(Invitation, old.superseded_by_id, authorize?: false)]

            {:error, _} ->
              refute target.id == List.last(chain).id, "the live link could not be resent"
              chain
          end
        end)

      pending = email |> rows(tenant.id) |> Enum.filter(&pending?/1)

      assert [only] = pending
      assert only.id == List.last(chain).id
    end
  end
end
