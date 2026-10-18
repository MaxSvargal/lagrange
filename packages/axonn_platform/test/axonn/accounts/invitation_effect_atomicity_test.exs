defmodule Axonn.Accounts.InvitationEffectAtomicityTest do
  @moduledoc """
  `platform/FR-021` -- an invitation commits with its mail effect or not at
  all: an outbox that refuses the record takes the invitation with it.
  """
  # Sync: swaps the node-global outbox.
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Accounts.Invitation
  alias Axonn.Platform.TestSupport.Generators

  defmodule RefusingOutbox do
    @moduledoc false
    @behaviour Axonn.Resource.Effects.Outbox

    @impl true
    def record(_entry), do: {:error, :outbox_refused}

    @impl true
    def recorded?(effect, key), do: Axonn.Effects.Outbox.recorded?(effect, key)

    @impl true
    def run_due, do: :ok
  end

  setup do
    previous = Application.fetch_env!(:axonn_resource, :effects_outbox)
    Application.put_env(:axonn_resource, :effects_outbox, RefusingOutbox)
    on_exit(fn -> Application.put_env(:axonn_resource, :effects_outbox, previous) end)

    tenant = Generators.Tenancy.active_tenant()
    {inviter, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, tenant)
    %{tenant: tenant, inviter: inviter}
  end

  @tag subject: "Axonn.Accounts/invitation-effect-outbox-refuses-created"
  test "an invitation whose effect the outbox refuses is not created", ctx do
    email = "unrecorded-#{System.unique_integer([:positive])}@example.test"

    assert {:error, _error} = Axonn.Accounts.invite(email, ctx.tenant.id, %{}, actor: ctx.inviter)

    assert [] =
             Invitation
             |> Ash.Query.filter(email == ^email)
             |> Ash.read!(authorize?: false)
  end
end
