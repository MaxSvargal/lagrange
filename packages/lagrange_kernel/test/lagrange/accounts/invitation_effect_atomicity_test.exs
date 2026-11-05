defmodule Lagrange.Accounts.InvitationEffectAtomicityTest do
  @moduledoc """
  `platform/FR-021` -- an invitation commits with its mail effect or not at
  all: an outbox that refuses the record takes the invitation with it.
  """
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  alias Lagrange.Accounts.Invitation
  alias Lagrange.Platform.TestSupport.Generators

  defmodule RefusingOutbox do
    @moduledoc false
    @behaviour Lagrange.Resource.Effects.Outbox

    @impl true
    def record(_entry), do: {:error, :outbox_refused}

    @impl true
    def recorded?(effect, key, tenant_id), do: Lagrange.Outbox.recorded?(effect, key, tenant_id)

    @impl true
    def run_due, do: :ok
  end

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_resource, effects_outbox: RefusingOutbox)
    tenant = Generators.Tenancy.active_tenant()
    {inviter, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, tenant)
    %{tenant: tenant, inviter: inviter}
  end

  @tag subject: "Lagrange.Accounts/invitation-effect-outbox-refuses-created"
  test "an invitation whose effect the outbox refuses is not created", ctx do
    email = "unrecorded-#{System.unique_integer([:positive])}@example.test"

    assert {:error, _error} =
             Lagrange.Accounts.invite(email, ctx.tenant.id, %{}, actor: ctx.inviter)

    assert [] =
             Invitation
             |> Ash.Query.filter(email == ^email)
             |> Ash.read!(authorize?: false)
  end
end
