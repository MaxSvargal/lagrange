defmodule Lagrange.Accounts.InvitationRegistrationJudgeTest do
  @moduledoc "A registration from an invitation is judged by the inviting organization (`accounts/FR-071`)."
  # protects: an invited person registering a password their organization refuses
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Accounts.User
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators

  @nine "nine char"

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)

    o = Generators.Tenancy.active_tenant()
    {inviter, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, o)
    Authority.sign_in(o.id, :judge_password, 12)

    email = "x-#{System.unique_integer([:positive])}@example.com"

    invitation =
      Invitation
      |> Ash.Changeset.for_create(:invite, %{email: email, tenant_id: o.id}, actor: inviter)
      |> Ash.create!()

    %{o: o.id, email: email, invitation: invitation}
  end

  defp register(email, password, extra \\ %{}) do
    User
    |> Ash.Changeset.for_create(
      :register_with_password,
      Map.merge(%{email: email, password: password, password_confirmation: password}, extra),
      authorize?: false
    )
    |> Ash.create()
  end

  defp account?(email),
    do: match?({:ok, %User{}}, Accounts.get_user_by_email(email, authorize?: false))

  defp pending?(invitation) do
    {:ok, pending} = Accounts.pending_invitations_for(invitation.email, authorize?: false)
    Enum.any?(pending, &(&1.id == invitation.id))
  end

  defp password_message({:error, %{errors: errors}}),
    do: Enum.find_value(errors, &(Map.get(&1, :field) == :password && &1.message))

  defp password_message(_result), do: nil

  @tag scenario: "accounts/FR-071/S1"
  test "a password the inviting organization refuses creates no account", ctx do
    refused = register(ctx.email, @nine, %{invitation_id: ctx.invitation.id})

    assert password_message(refused) =~ "at least 12 characters"
    refute account?(ctx.email)
    assert pending?(ctx.invitation)
  end

  @tag scenario: "accounts/FR-071/S2"
  test "a registration naming no invitation is judged by no organization", ctx do
    assert {:ok, %User{}} = register(ctx.email, @nine)
    assert account?(ctx.email)
    assert Authority.judge_calls(ctx.o) == []
  end

  @tag subject:
         "Lagrange.Accounts.User.Changes.JudgePassword/invitation-for-another-address-ignored"
  test "an invitation pending for another address judges nothing", ctx do
    other = "y-#{System.unique_integer([:positive])}@example.com"

    assert {:ok, %User{}} = register(other, @nine, %{invitation_id: ctx.invitation.id})
    assert Authority.judge_calls(ctx.o) == []
  end
end
