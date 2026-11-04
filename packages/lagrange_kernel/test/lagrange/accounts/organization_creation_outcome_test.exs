defmodule Lagrange.Accounts.OrganizationCreation.OutcomeTest do
  @moduledoc """
  The wrapper the creation path cannot leave without passing through
  (017 `FR-052`, amended a fourth time; `FR-048`).

  ## Why the exits are tested here and not through `create/2`

  > Exits include: a returned error, a raise, a process exit, and a timeout.

  Three of those four are **not reachable through `create/2` in this dependency
  set**: `AshPostgres.DataLayer.bulk_create/3` rescues every exception raised
  while creating a tenant and its catch-all `handle_raised_error/4` converts any
  exception into `{:error, Ash.Error.to_ash_error(…)}`.

  ⚠️ So the guarantee cannot rest on what is reachable today: a dependency
  upgrade, an added `GenServer.call` or a throwing hook makes an exit live.

  This file drives the mechanism directly, and
  `Lagrange.Accounts.OrganizationCreationExitsTest` drives the front door.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Accounts.OrganizationCreation
  alias Lagrange.Accounts.OrganizationCreation.Outcome
  alias Lagrange.Accounts.Telemetry

  # The declared list, not an inline literal, so a
  # renamed event cannot silently stop being watched here.
  @terminal Telemetry.events()

  @user_id "user-under-test"

  setup do
    watch(@terminal)
    :ok
  end

  describe "an exit that returns" do
    @tag subject:
           "Lagrange.Accounts.OrganizationCreation.Outcome/founded-organization-emits-one-created"
    test "a founded organization emits one :created carrying the organization" do
      tenant = tenant()

      assert {:ok, %{founded?: true}} =
               settle(fn -> {:ok, %{tenant: tenant, membership: :granted, founded?: true}} end)

      assert [{[:lagrange, :accounts, :organization, :created], metadata}] = emitted()
      assert metadata.user_id == @user_id
      assert metadata.tenant_id == tenant.id
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation.Outcome/re-submission-emits-one-existing"
    test "a re-submission emits one :existing rather than a second :created" do
      tenant = tenant()

      assert {:ok, %{founded?: false}} =
               settle(fn -> {:ok, %{tenant: tenant, membership: :granted, founded?: false}} end)

      assert [{[:lagrange, :accounts, :organization, :existing], _metadata}] = emitted()
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation.Outcome/refusal-emits-one-refused-returns"
    test "a refusal emits one :refused and returns an error `refusal/1` can read" do
      assert {:error, error} = settle(fn -> {:refused, :name_taken, "atlas"} end)

      assert OrganizationCreation.refusal(error) == :name_taken

      assert [{[:lagrange, :accounts, :organization, :refused], %{reason: :name_taken}}] =
               emitted()
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation.Outcome/failure-emits-one-failed-stage"
    test "a failure emits one :failed with its stage and returns the error unwrapped" do
      tenant = tenant()
      cause = %RuntimeError{message: "the database went away"}

      assert {:error, ^cause} = settle(fn -> {:failed, :provision_failed, cause, tenant} end)

      assert [{[:lagrange, :accounts, :organization, :failed], metadata}] = emitted()
      assert metadata.stage == :provision_failed
      assert metadata.tenant_id == tenant.id

      # ⚠️ No `schema_name` beside it (`tenancy/FR-001`): a payload key nothing
      # can be looked up by is a handle that lies.
      refute Map.has_key?(metadata, :schema_name)

      assert is_nil(OrganizationCreation.refusal(cause)),
             "a failure was readable as a refusal, which is the distinction FR-048 is about"
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation.Outcome/failure-wreckage-name-says-rather"
    test "a failure with no wreckage to name says so rather than inventing a handle" do
      assert {:error, :nope} = settle(fn -> {:failed, :bound_check_failed, :nope, nil} end)

      assert [{[:lagrange, :accounts, :organization, :failed], metadata}] = emitted()
      assert is_nil(metadata.tenant_id)
      refute Map.has_key?(metadata, :schema_name)
    end
  end

  describe "an exit that does not return" do
    @tag subject: "Lagrange.Accounts.OrganizationCreation.Outcome/raise-emits-one-failed-raises"
    test "a raise emits one :failed and then raises, with the original stacktrace" do
      assert_raise RuntimeError, "provisioning died", fn ->
        settle(fn -> raise "provisioning died" end)
      end

      assert [{[:lagrange, :accounts, :organization, :failed], metadata}] = emitted(),
             """
             A creation that raised emitted nothing.

             `FR-052`, amended a fourth time: "Every exit from the creation path
             emits exactly one terminal event -- including an exception."
             """

      assert metadata.stage == :raised
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation.Outcome/raise-re-raised-rather-converted"
    test "a raise is re-raised rather than converted into an error tuple" do
      # ⚠️ A wrapper that swallowed the exception would hand every caller an
      # `{:error, _}` indistinguishable from a refusal -- the `FR-048` defect,
      # rebuilt inside its own fix.
      result =
        try do
          settle(fn -> raise ArgumentError, "not an answer" end)
        rescue
          exception -> {:raised, exception}
        end

      assert {:raised, %ArgumentError{message: "not an answer"}} = result
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation.Outcome/stacktrace-still-points-code-raised"
    test "the stacktrace still points at the code that raised" do
      trace =
        try do
          settle(fn -> Enum.map(:not_a_list, & &1) end)
          nil
        rescue
          _exception -> __STACKTRACE__
        end

      assert Enum.any?(trace, fn {module, _fun, _arity, _location} -> module == Enum end),
             """
             The re-raise lost the original stacktrace, so an operator reading
             the crash sees the wrapper and not the code that failed.

             trace: #{inspect(trace, limit: 5)}
             """
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation.Outcome/process-exit-emits-one-failed"
    test "a process exit emits one :failed and then exits" do
      assert catch_exit(settle(fn -> exit(:shutdown) end)) == :shutdown

      assert [{[:lagrange, :accounts, :organization, :failed], metadata}] = emitted()
      assert metadata.stage == :exited
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation.Outcome/timeout-stage-because-something-may"
    test "a timeout is a stage of its own, because something may still be running" do
      reason = {:timeout, {GenServer, :call, [:some_server, :provision, 5000]}}

      assert catch_exit(settle(fn -> exit(reason) end)) == reason

      assert [{[:lagrange, :accounts, :organization, :failed], metadata}] = emitted()

      assert metadata.stage == :timed_out,
             """
             A timeout was reported as an ordinary exit.

             It is the one exit where the work may still be in flight behind the
             caller, and an operator responds to it differently.
             """
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation.Outcome/throw-emits-one-failed-re"
    test "a throw emits one :failed and then re-throws" do
      assert catch_throw(settle(fn -> throw(:nope) end)) == :nope

      assert [{[:lagrange, :accounts, :organization, :failed], metadata}] = emitted()
      assert metadata.stage == :thrown
    end
  end

  describe "an exit nobody wrote down" do
    @tag subject:
           "Lagrange.Accounts.OrganizationCreation.Outcome/term-terminal-event-raises-loudly"
    test "a term with no terminal event raises, loudly and exactly once" do
      # ⚠️ A new exit returning a term outside the vocabulary does not slip out
      # silently: classification raises, the wrapper emits one `:failed` naming
      # the unclassified term, and the exception surfaces.
      assert_raise ArgumentError, ~r/no terminal event/, fn ->
        settle(fn -> {:error, :a_shape_from_the_future} end)
      end

      assert [{[:lagrange, :accounts, :organization, :failed], metadata}] = emitted()
      assert metadata.stage == :raised
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation.Outcome/unclassified-success-mistaken-one"
    test "an unclassified success is not mistaken for one" do
      assert_raise ArgumentError, ~r/no terminal event/, fn ->
        settle(fn -> :ok end)
      end

      assert [{[:lagrange, :accounts, :organization, :failed], _metadata}] = emitted()
    end
  end

  describe "the handle on the wreckage" do
    @tag subject: "Lagrange.Accounts.OrganizationCreation.Outcome/looked-path-return-normally"
    test "is looked up only when the path does not return normally" do
      counter = :counters.new(1, [])

      lookup = fn ->
        :counters.add(counter, 1, 1)
        tenant()
      end

      assert {:ok, _result} =
               Outcome.settle(@user_id, lookup, fn ->
                 {:ok, %{tenant: tenant(), membership: :granted, founded?: true}}
               end)

      assert :counters.get(counter, 1) == 0,
             "the happy path paid for a wreckage query it had no use for"

      assert catch_exit(Outcome.settle(@user_id, lookup, fn -> exit(:boom) end)) == :boom
      assert :counters.get(counter, 1) == 1
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation.Outcome/lookup-fails-replace-crash-describing"
    test "a lookup that fails does not replace the crash it was describing" do
      # ⚠️ A failing lookup during a crash must cost the event its handle, not
      # cost the caller its exception.
      lookup = fn -> raise "the database is also gone" end

      assert_raise RuntimeError, "provisioning died", fn ->
        Outcome.settle(@user_id, lookup, fn -> raise "provisioning died" end)
      end

      assert [{[:lagrange, :accounts, :organization, :failed], metadata}] = emitted()
      assert is_nil(metadata.tenant_id)
    end
  end

  # ---------------------------------------------------------------------------

  defp settle(fun), do: Outcome.settle(@user_id, fn -> nil end, fun)

  # `id` is the whole of the handle the failure event can name (`tenancy/FR-001`).
  defp tenant do
    %Lagrange.Tenancy.Tenant{id: Ecto.UUID.generate(), name: "atlas"}
  end

  defp watch(events) do
    handler = "outcome-#{System.unique_integer([:positive])}"
    test = self()

    :ok =
      :telemetry.attach_many(
        handler,
        events,
        # Only this file's user: async tests elsewhere emit identity
        # events of their own on the same global handlers.
        fn
          event, _measurements, %{user_id: @user_id} = metadata, _config ->
            send(test, {:telemetry, event, metadata})

          _event, _measurements, _metadata, _config ->
            :ok
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  # Everything in the mailbox, so that "exactly one" is asserted rather than
  # "at least one" -- which `assert_receive` alone cannot tell apart.
  defp emitted(collected \\ []) do
    receive do
      {:telemetry, event, metadata} -> emitted([{event, metadata} | collected])
    after
      0 -> Enum.reverse(collected)
    end
  end
end
