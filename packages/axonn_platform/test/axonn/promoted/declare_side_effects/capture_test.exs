defmodule Axonn.Promoted.DeclareSideEffects.CaptureTest do
  @moduledoc """
  `platform/FR-022/S1` -- an effect is captured, not run.
  """
  use Axonn.Platform.DataCase, async: false
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  import Swoosh.TestAssertions

  require Ash.Query

  alias Axonn.Resource.Effects.Testing
  alias Axonn.Platform.TestSupport.Generators

  @moduletag subject: "platform/FR-022/an-invitation-s-mail-effect-is"

  test "an invitation's mail effect is recorded, and runs only when the test runs effects" do
    tenant = Generators.Tenancy.active_tenant()
    {inviter, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, tenant)
    email = "captured-#{System.unique_integer([:positive])}@example.test"

    invitation = Axonn.Accounts.invite!(email, tenant.id, %{}, actor: inviter)

    Testing.assert_effect(:send_invitation, key: invitation.id)
    Testing.refute_effect(:send_invitation, key: Ash.UUID.generate())
    assert_no_email_sent()
    refute_enqueued(worker: Axonn.Accounts.IdentityMail, args: %{"to" => [email]})

    Testing.run_effects()

    assert [%{state: :done}] =
             Axonn.Effects.Run
             |> Ash.Query.filter(effect == "send_invitation" and key == ^to_string(invitation.id))
             |> Ash.read!(authorize?: false)
  end
end
