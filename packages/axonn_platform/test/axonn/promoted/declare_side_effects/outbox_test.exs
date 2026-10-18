defmodule Axonn.Promoted.DeclareSideEffects.OutboxTest do
  @moduledoc """
  `platform/FR-021/S1` -- a rolled-back action leaves no effect.
  `platform/FR-021/S2` -- an effect key recorded twice runs once.
  `platform/FR-021/S3` -- a failing effect retries and records its error.
  `platform/FR-022/S1` -- an effect is recorded, not run.
  """
  use Axonn.Platform.DataCase, async: true
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  import Swoosh.TestAssertions

  require Ash.Query

  alias Axonn.Resource.Effects
  alias Axonn.Resource.Effects.Testing
  alias Axonn.Platform.TestSupport.Generators

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {inviter, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, tenant)
    %{tenant: tenant, inviter: inviter}
  end

  defp invite(ctx) do
    email = "invited-#{System.unique_integer([:positive])}@example.test"
    Axonn.Accounts.invite!(email, ctx.tenant.id, %{}, actor: ctx.inviter)
  end

  defp runs(effect, key) do
    Axonn.Effects.Run
    |> Ash.Query.filter(effect == ^effect and key == ^to_string(key))
    |> Ash.read!(authorize?: false)
  end

  defp ran_by_this_test do
    parent = self()

    Effects.bind(:send_invitation, fn payload, _context ->
      send(parent, {:ran, payload})
      :ok
    end)
  end

  @tag subject: "platform/FR-021/a-rolled-back-invitation-leaves-no"
  test "a rolled-back invitation leaves no effect and nothing ran before the rollback", ctx do
    ran_by_this_test()
    parent = self()

    assert {:error, :undone} =
             Axonn.Platform.TestRepo.transaction(fn ->
               invitation = invite(ctx)
               send(parent, {:invited, invitation.id})
               refute_received {:ran, _payload}
               Axonn.Platform.TestRepo.rollback(:undone)
             end)

    assert_received {:invited, id}
    Testing.refute_effect(:send_invitation, key: id)
    assert runs("send_invitation", id) == []

    Testing.run_effects()
    refute_received {:ran, _payload}
  end

  @tag subject: "platform/FR-021/recording-one-invitation-s-mail-effect"
  test "recording one invitation's mail effect twice runs it once", ctx do
    ran_by_this_test()
    invitation = invite(ctx)

    assert {:ok, :duplicate} = Effects.enqueue(invitation, :send_invitation)
    assert [_one] = runs("send_invitation", invitation.id)

    Testing.run_effects()
    Testing.run_effects()

    assert_received {:ran, _payload}
    refute_received {:ran, _payload}
  end

  @tag subject: "platform/FR-021/a-failing-mail-effect-is-retried"
  test "a failing mail effect is retried, its error recorded, and the invitation stands", ctx do
    Effects.bind(:send_invitation, fn _payload, _context ->
      {:error, "smtp refused the message"}
    end)

    invitation = invite(ctx)

    Testing.run_effects()
    Testing.run_effects()

    assert [run] = runs("send_invitation", invitation.id)
    assert run.attempts == 2
    assert run.last_error =~ "smtp refused the message"
    refute run.state in [:done, :discarded]

    assert Ash.get!(Axonn.Accounts.Invitation, invitation.id, authorize?: false)
  end

  @tag subject: "platform/FR-022/an-invitation-s-mail-effect-is"
  test "an invitation's mail effect is recorded, and runs only when the test runs effects", ctx do
    email = "recorded-#{System.unique_integer([:positive])}@example.test"
    invitation = Axonn.Accounts.invite!(email, ctx.tenant.id, %{}, actor: ctx.inviter)

    Testing.assert_effect(:send_invitation, key: invitation.id)
    Testing.refute_effect(:send_invitation, key: Ash.UUID.generate())
    assert_no_email_sent()
    refute_enqueued(worker: Axonn.Accounts.IdentityMail, args: %{"to" => [email]})

    Testing.run_effects()

    assert [%{state: :done}] = runs("send_invitation", invitation.id)
  end
end
