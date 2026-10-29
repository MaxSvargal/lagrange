defmodule Lagrange.Accounts.OrganizationCreationExitsTest do
  @moduledoc """
  Every exit from the creation path emits exactly one terminal event
  (`FR-052`, `FR-048`).

  > Every exit from the creation path emits exactly one terminal event —
  > including an exception. […] Exits include: a returned error, a raise, a
  > process exit, and a timeout.

  This file holds the exits that go through the front door. The raise, exit,
  throw and timeout are `Lagrange.Accounts.OrganizationCreation.OutcomeTest`,
  which drives the wrapper directly: `AshPostgres.DataLayer.bulk_create/3` turns
  any exception into `{:error, Ash.Error.to_ash_error(…)}`, so no data-layer
  failure raises out of `create/2`.

  ## The main case: the creation dies after the row commits

  `:provision` is one `INSERT`, and leaves the row in `:provisioning`;
  `adopt/3` (the grant, then the activate) runs afterwards and can die. The test
  injects that by revoking `INSERT` on `memberships`. The event must be a
  `:failed` with stage `:adoption_failed` and the wreckage's `tenant_id`, not a
  `:refused` telling the person the organization is "still being prepared":
  per `FR-048` a refusal is an answer, and this is a failure.
  """
  # Sync: shared_sandbox -- revokes INSERT on memberships for the shared database role.
  use Lagrange.Platform.DataCase, async: false

  require Ash.Query

  alias Lagrange.Accounts.OrganizationCreation
  alias Lagrange.Accounts.Telemetry
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Tenancy.Tenant

  # The declared list, not an inline literal, so a
  # renamed event cannot silently stop being watched here.
  @terminal Telemetry.events()

  describe "a provision that dies after committing its row (FR-052)" do
    @tag subject: "Lagrange.Accounts.OrganizationCreation/reports-failure-operator-act-refusal"
    test "reports a failure an operator can act on, not a refusal telling the person to wait" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("dies-after-commit")

      watch(@terminal)
      without_membership_inserts()

      outcome = OrganizationCreation.create(user, name)

      # The wreckage this attempt left. Asserted first: if provisioning failed
      # before committing anything there is nothing for an operator to act on
      # and this test is not reproducing the case it is about.
      wreck = stored_tenant_named(name)

      refute is_nil(wreck),
             "provisioning failed without leaving a row, so this is not the main case FR-052 names"

      assert wreck.state == :provisioning

      assert_receive {:telemetry, [:lagrange, :accounts, :organization, :failed], _measurements,
                      %{stage: stage, tenant_id: tenant_id} = metadata},
                     0,
                     """
                     A creation that failed in the infrastructure emitted no
                     `[…, :organization, :failed]` event.

                     `Lagrange.Accounts.OrganizationCreation`'s own moduledoc says
                     "every terminal outcome emits exactly one event of its own".
                     The row exists by the time this returns, and nothing
                     anywhere names it.
                     """

      assert stage == :adoption_failed
      assert tenant_id == wreck.id

      # ⚠️ The id is the whole handle (`tenancy/FR-001`): a `schema_name` in this
      # payload means per-tenant schemas are back with it.
      refute Map.has_key?(metadata, :schema_name)

      refute_received {:telemetry, [:lagrange, :accounts, :organization, :refused], _m, _md},
                      """
                      An infrastructure failure was reported as a refusal.

                      The person was told the organization is "still being
                      prepared" about a provision that has already died, and the
                      operator's refusal counter moved for something nobody
                      refused.
                      """

      assert {:error, error} = outcome

      assert is_nil(OrganizationCreation.refusal(error)),
             """
             An infrastructure failure came back as a refusal.

             `FR-048`: a refused creation must be distinguishable from one that
             failed, and `refusal/1` answering `nil` is how a caller tells them
             apart: a caller turns that `nil` into a server error rather than an
             answer about the person's own input.
             """
    end
  end

  describe "exactly one terminal event, on every outcome (FR-048)" do
    for {outcome, event} <- [
          founded: :created,
          resubmitted: :existing,
          blank_name: :refused,
          unauthenticated: :refused
        ] do
      @tag subject:
             "Lagrange.Accounts.OrganizationCreation/each-outcome-emits-one-terminal-event/#{outcome}"
      test "#{outcome} emits one #{inspect(event)} and nothing else" do
        attempt = attempt(unquote(outcome))
        watch(@terminal)

        attempt.()

        assert [[:lagrange, :accounts, :organization, unquote(event)]] == drained_events()
      end
    end
  end

  defp attempt(:founded) do
    {user, _password} = Generators.Accounts.user()
    name = unique_name("founded")
    fn -> assert {:ok, %{founded?: true}} = OrganizationCreation.create(user, name) end
  end

  defp attempt(:resubmitted) do
    {user, _password} = Generators.Accounts.user()
    name = unique_name("resubmitted")
    assert {:ok, _created} = OrganizationCreation.create(user, name)
    fn -> assert {:ok, %{founded?: false}} = OrganizationCreation.create(user, name) end
  end

  defp attempt(:blank_name) do
    {user, _password} = Generators.Accounts.user()
    fn -> assert {:error, _error} = OrganizationCreation.create(user, "   ") end
  end

  defp attempt(:unauthenticated),
    do: fn -> assert {:error, _error} = OrganizationCreation.create(nil, "anything") end

  # ---------------------------------------------------------------------------

  defp unique_name(prefix), do: "#{prefix}-#{System.unique_integer([:positive])}"

  defp stored_tenant_named(name) do
    Tenant
    |> Ash.Query.filter(name == ^name)
    |> Ash.read_one!(authorize?: false)
  end

  # The membership `INSERT` fails for the role, which is what a lock timeout, a
  # constraint the row cannot satisfy or an exhausted database produces from the
  # caller's side: the tenant row commits, `adopt/3` runs afterwards and dies,
  # and nobody is a member of the organization that now holds the name. The
  # grant is the one step that can fail with the row already on disk.
  #
  # ⚠️ The grant is restored by an `on_exit` registered **before** the revoke,
  # so a failing assertion cannot leave the database unable to record one.
  defp without_membership_inserts do
    username = Lagrange.Platform.TestRepo.config()[:username]

    on_exit(fn ->
      Ecto.Adapters.SQL.query!(
        Lagrange.Platform.TestRepo,
        "GRANT INSERT ON memberships TO #{username}",
        []
      )
    end)

    Ecto.Adapters.SQL.query!(
      Lagrange.Platform.TestRepo,
      "REVOKE INSERT ON memberships FROM #{username}",
      []
    )
  end

  defp watch(events) do
    handler = "organization-exits-#{System.unique_integer([:positive])}"
    test = self()

    :ok =
      :telemetry.attach_many(
        handler,
        events,
        fn event, measurements, metadata, _config ->
          send(test, {:telemetry, event, measurements, metadata})
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  defp drained_events(collected \\ []) do
    receive do
      {:telemetry, event, _measurements, _metadata} -> drained_events([event | collected])
    after
      0 -> Enum.reverse(collected)
    end
  end
end
