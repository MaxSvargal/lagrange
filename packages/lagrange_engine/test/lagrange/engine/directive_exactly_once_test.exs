defmodule Lagrange.Engine.DirectiveExactlyOnceTest do
  @moduledoc """
  Two boundaries asking for the same run's pending sentences at the same
  instant deliver each sentence to exactly one of them (`agents/FR-092`).

  ## Why a property and not a table of examples

  Exactly-once is a statement about *every* interleaving, and the interleavings
  are not the author's to choose: how many sentences are waiting, how many
  boundaries arrive together and which of them wins the lock are all decided by
  the scheduler. A table would assert the orderings someone thought of.
  `stream_data` varies the shape -- one to eight sentences, one to four
  simultaneous takers -- and the claim is checked against each of them.

  ## Why `:real_schemas`

  ⚠️ Row-lock contention cannot be observed inside the SQL sandbox, for the
  reason `Lagrange.Engine.EventSeqConcurrencyTest` records at length: every
  process borrows the owner's single connection, so two takers never sit inside
  `take_pending/2` at once and an implementation that takes no lock at all is
  indistinguishable from one that does. `:real_schemas` puts the repo in
  `:auto` mode -- statements commit, separate processes get separate
  connections -- which is what gives the assertions below their teeth. This
  module is one of the few that earns the tag under `Lagrange.Engine.Test.DataCase`'s
  criterion: it asserts on behaviour needing two simultaneous distinct
  connections.

  ## What each assertion rules out

  * **Every sentence reached someone.** Rules out `SKIP LOCKED` with a taker
    that abandons what it skipped -- a sentence silently lost rather than
    delivered late.
  * **No sentence reached two.** The requirement itself: a second instruction
    nobody gave.
  * **Nothing is left pending.** Rules out a mark that never happened; the
    first two assertions hold vacuously for a run whose rows were only read.
  * **Each taker got its sentences oldest first.** The person's order, which
    the lock must not shuffle.
  """
  # Sync: shared_sandbox -- commits past the sandbox, so a reader across tenants sees its rows
  use Lagrange.Engine.Test.DataCase, async: false
  use ExUnitProperties

  import Lagrange.TestKit.Context, only: [tenant_opts: 1]

  @moduletag :committing

  alias Lagrange.Engine
  alias Lagrange.Engine.Directives
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.RunDirective
  alias Lagrange.Engine.Test.Generators

  @tag subject: "Lagrange.Engine.Directives/every-pending-sentence-taken-exactly"
  property "every pending sentence is taken by exactly one concurrent boundary" do
    check all(
            bodies <- list_of(string(:alphanumeric, min_length: 1), min_length: 1, max_length: 8),
            takers <- integer(1..4),
            max_runs: 12
          ) do
      ctx = fixture()

      addressed =
        for body <- bodies do
          {:ok, directive} =
            Directives.address(ctx.run.id, :say, body, ctx.scope)

          directive.id
        end

      taken =
        1..takers
        |> Task.async_stream(
          fn _taker ->
            :ok = Ecto.Adapters.SQL.Sandbox.checkout(Lagrange.Platform.TestRepo, sandbox: false)
            # ⚠️ `Lagrange.Engine.Events.transact/2` and not
            # `Lagrange.Platform.TestRepo.transaction/1`: a transaction Ash did not open leaves
            # `:ash_started_transaction?` unset, so the marks' notifications are
            # collected by nobody and every take reports `Missed N
            # notifications`. That moduledoc records the reasoning; this is the
            # transaction a real boundary opens, so it is the one the property
            # runs in.
            {:ok, directives} =
              Events.transact([RunDirective], fn ->
                {:ok, directives} = Directives.take_pending(ctx.run.id, ctx.scope)
                directives
              end)

            directives
          end,
          max_concurrency: takers,
          timeout: 30_000
        )
        |> Enum.map(fn {:ok, directives} -> directives end)

      ids = Enum.flat_map(taken, fn directives -> Enum.map(directives, & &1.id) end)

      assert Enum.sort(ids) == Enum.sort(addressed)
      assert Enum.uniq(ids) == ids
      assert Engine.list_pending_directives!(ctx.run.id, ctx.scope) == []

      for directives <- taken do
        stamps = Enum.map(directives, & &1.inserted_at)
        assert stamps == Enum.sort(stamps, DateTime)
        assert Enum.all?(directives, &(not is_nil(&1.delivered_at)))
      end

      cleanup(ctx)
    end
  end

  # ⚠️ Built per generated case rather than in `setup`: `:auto` mode commits,
  # so a run reused across cases would carry the previous case's delivered rows
  # and "nothing is left pending" would stop meaning anything.
  defp fixture do
    tenant_id = LagrangeTestKit.Database.committing_tenant(Lagrange.Platform.TestRepo)
    scope = tenant_opts(tenant_id)

    project = Generators.project(owner_ref: tenant_id, name: "directive-once")
    thread = Engine.open_thread!(tenant_id, project.id, %{title: "directives"}, scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant_id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          starting_stage: :say,
          instruction: "build the thing"
        },
        scope
      )

    %{run: run, thread: thread, project: project, scope: scope}
  end

  defp cleanup(ctx) do
    Repo.query!("delete from engine_run_directives where run_id = $1", [
      Ecto.UUID.dump!(ctx.run.id)
    ])

    Repo.query!("delete from engine_artifacts where run_id = $1", [Ecto.UUID.dump!(ctx.run.id)])
    Repo.query!("delete from engine_run_events where run_id = $1", [Ecto.UUID.dump!(ctx.run.id)])
    Repo.query!("delete from engine_runs where id = $1", [Ecto.UUID.dump!(ctx.run.id)])
    Repo.query!("delete from engine_threads where id = $1", [Ecto.UUID.dump!(ctx.thread.id)])
    Repo.query!("delete from hosting_projects where id = $1", [Ecto.UUID.dump!(ctx.project.id)])
  end
end
