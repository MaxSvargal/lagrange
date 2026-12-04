defmodule Lagrange.Promoted.DeclareSideEffects.EffectRecordedTest do
  @moduledoc """
  `platform/FR-022/S1` -- an effect is recorded, not run.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import Swoosh.TestAssertions

  require Ash.Query

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Resource.Effects.Testing

  @tag subject: "platform/FR-022/an-invitation-s-mail-effect-is"
  test "an invitation's mail effect is recorded, and runs only when the test runs effects" do
    tenant = Generators.Tenancy.active_tenant()
    {inviter, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, tenant)
    email = "recorded-#{System.unique_integer([:positive])}@example.test"

    invitation = Lagrange.Accounts.invite!(email, tenant.id, %{}, actor: inviter)

    Testing.assert_effect(:send_invitation, key: invitation.id, tenant: tenant)
    Testing.refute_effect(:send_invitation, key: Ash.UUID.generate(), tenant: tenant)
    assert_no_email_sent()
    refute_enqueued(worker: Lagrange.Accounts.IdentityMail, args: %{"to" => [email]})

    Testing.run_effects()

    assert [%{state: :done}] =
             Lagrange.Outbox.Run
             |> Ash.Query.filter(effect == "send_invitation" and key == ^to_string(invitation.id))
             |> Ash.read!(authorize?: false, load: [:state])
  end
end
