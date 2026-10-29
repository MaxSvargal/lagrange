defmodule Lagrange.Tenancy.WorkerScopingTest do
  @moduledoc """
  Background work stays correctly scoped (002 T039–T041, SC-008, FR-019–FR-022).

  The volume test is the load-bearing one: a single job running correctly proves
  little, because contamination shows up when one worker process handles two
  tenants' jobs in sequence. So jobs for two tenants are interleaved on a shared
  pool and every write is checked for which store it landed in.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.NoteWriter
  alias Lagrange.Platform.TestSupport.Notes

  describe "volume contamination (SC-008)" do
    @tag subject: "Lagrange.Tenancy/100-interleaved-jobs-across-two"
    test "100 interleaved jobs across two tenants contaminate neither" do
      {tenant_a, scope_a} = Generators.Tenancy.tenant_with_scope()
      {tenant_b, scope_b} = Generators.Tenancy.tenant_with_scope()

      jobs =
        Enum.map(1..100, fn i ->
          # Interleaved on purpose: alternating tenants on a shared pool is the
          # arrangement that surfaces context bleeding between consecutive jobs.
          {tenant, label} =
            if rem(i, 2) == 0, do: {tenant_a, "a-#{i}"}, else: {tenant_b, "b-#{i}"}

          %{"tenant_id" => tenant.id, "body" => label}
        end)

      Enum.each(jobs, fn args ->
        assert {:ok, _} = perform_job(NoteWriter, args)
      end)

      {:ok, a_notes} = Notes.list_notes(scope: scope_a)
      {:ok, b_notes} = Notes.list_notes(scope: scope_b)

      a_bodies = Enum.map(a_notes, & &1.body)
      b_bodies = Enum.map(b_notes, & &1.body)

      assert length(a_bodies) == 50
      assert length(b_bodies) == 50

      # Zero contamination in either direction.
      assert Enum.all?(a_bodies, &String.starts_with?(&1, "a-"))
      assert Enum.all?(b_bodies, &String.starts_with?(&1, "b-"))
    end
  end

  describe "retries rebuild scope (FR-021)" do
    @tag subject: "Lagrange.Tenancy/attempt-resolves-tenant-args-failed"
    test "each attempt resolves the tenant from args, not from the failed attempt" do
      {tenant, scope} = Generators.Tenancy.tenant_with_scope()
      reply_to = self() |> :erlang.pid_to_list() |> List.to_string()

      args = %{"tenant_id" => tenant.id, "body" => "retried", "reply_to" => reply_to}

      assert {:error, :deliberate_failure} =
               perform_job(Lagrange.Platform.TestSupport.FlakyNoteWriter, args, attempt: 1)

      assert_receive {:attempt, 1, first_tenant}

      assert :ok = perform_job(Lagrange.Platform.TestSupport.FlakyNoteWriter, args, attempt: 2)
      assert_receive {:attempt, 2, second_tenant}

      # Both attempts independently resolved the same tenant from args.
      assert first_tenant == tenant.id
      assert second_tenant == tenant.id

      {:ok, notes} = Notes.list_notes(scope: scope)
      assert Enum.map(notes, & &1.body) == ["retried"]
    end
  end

  describe "malformed args fail without executing (FR-022)" do
    @tag subject: "Lagrange.Tenancy/job-tenant-reference-cancelled-writes"
    test "a job with no tenant reference is cancelled and writes nothing" do
      {_tenant, scope} = Generators.Tenancy.tenant_with_scope()

      assert {:cancel, :tenant_not_determinable} =
               perform_job(NoteWriter, %{"body" => "no-tenant"})

      assert {:ok, []} = Notes.list_notes(scope: scope)
    end

    @tag subject: "Lagrange.Tenancy/job-naming-non-existent-tenant"
    test "a job naming a non-existent tenant is cancelled and writes nothing" do
      {_tenant, scope} = Generators.Tenancy.tenant_with_scope()

      assert {:cancel, :tenant_not_found} =
               perform_job(NoteWriter, %{
                 "tenant_id" => Ash.UUID.generate(),
                 "body" => "ghost"
               })

      assert {:ok, []} = Notes.list_notes(scope: scope)
    end

    @tag subject: "Lagrange.Tenancy/default-tenant-substituted-reference-missing"
    test "no default tenant is substituted when the reference is missing" do
      {tenant_a, scope_a} = Generators.Tenancy.tenant_with_scope()
      {_tenant_b, scope_b} = Generators.Tenancy.tenant_with_scope()

      # With exactly one active tenant it would be possible to "helpfully" guess.
      assert {:cancel, _} = perform_job(NoteWriter, %{"body" => "guessable"})

      assert {:ok, []} = Notes.list_notes(scope: scope_a)
      assert {:ok, []} = Notes.list_notes(scope: scope_b)
      assert tenant_a.state == :active
    end
  end
end
