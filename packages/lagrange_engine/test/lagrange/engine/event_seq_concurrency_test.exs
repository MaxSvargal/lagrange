defmodule Lagrange.Engine.EventSeqConcurrencyTest do
  @moduledoc """
  `RunEvent.seq` is gapless and monotonic when two processes emit at once.

  ## Why this is a separate file, and why it keeps `:real_schemas`

  ⚠️ Row-lock contention **cannot be observed inside the SQL sandbox**, for the
  reason `Lagrange.Tenancy.FairEngineLockingTest` already records: every process
  there shares one enclosing transaction, so concurrent emitters serialise at
  the connection and never contend for the run row's lock at all. A contiguity
  test written in `durable_events_test.exs` would pass whether or not the
  allocation took a lock -- and that is the whole of what is being claimed.

  `:real_schemas` maps to `Ecto.Adapters.SQL.Sandbox.mode(:auto)`: statements
  commit and separate processes get separate connections. This module is one of
  the few that earns the tag under the criterion in `Lagrange.Engine.Test.DataCase` -- it
  asserts on behaviour that needs two or more simultaneous distinct database
  connections, and it is not merely a test that spawns.

  ⚠️ **MEASURED 2026-09-03 in both directions**, because "this test needs the
  tag" is exactly the claim the tag was previously handed out on without
  evidence. the allocation in `Lagrange.Engine.Changes.EmitRunEvent` was replaced with
  the naive read-then-write form -- `SET last_event_seq = (SELECT
  COALESCE(MAX(seq), 0) + 1 FROM engine_run_events WHERE run_id = $1)` -- and the
  test run twice against it:

  | this module | naive allocation | verdict |
  | --- | --- | --- |
  | without the tag | **1 passed** | asserts nothing |
  | with the tag | 0/1, `unique_violation` at line 92 | detects it |

  Untagged, all eight emitters borrow the owner's one connection, so no two are
  ever inside the allocation at once and the wrong implementation is
  indistinguishable from the right one. The tag is what gives the assertions
  below their teeth.

  ## The wrong allocation, measured rather than argued

  MEASURED against this database, with `SELECT COALESCE(MAX(seq), 0) + 1`
  substituted for the counter update and everything else held the same:

  | | attempted | refused | persisted |
  |---|---|---|---|
  | 8 processes x 10 | 80 | **62** (`unique_violation`) | 18 |
  | 1 process x 80 | 80 | 0 | 80 |

  Two things follow, and the second is the one worth keeping.

  1. The concurrency in this test is **real**. 62 collisions out of 80 is not a
     narrow window that happened to open; the emitters genuinely overlap, so the
     lock the implementation takes is genuinely doing something.
  2. Each of those 62 refusals is a `seq` that two processes computed
     identically. The `(run_id, seq)` identity turned every one of them into a
     lost event rather than a duplicated number -- **77% of the run's history
     silently discarded**, with the survivors reading as a clean 1..18. Remove
     the identity as well and the same 62 become rows sharing numbers, which is
     worse: `FR-025`'s cursor would then skip real events rather than end early.

  The naive form is correct in every test that has only one emitter, which is
  every test anyone writes first.
  """
  # Sync: shared_sandbox -- the sweep truncates every public table.
  use Lagrange.Engine.Test.DataCase, async: false
  # guards: agents-transcript requirement: sequence numbers are allocated under a row lock

  import Lagrange.TestKit.Context, only: [tenant_opts: 1]
  @moduletag :real_schemas

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @emitters 8
  @per_emitter 10

  setup do
    tenant_id = Ash.UUID.generate()
    scope = tenant_opts(tenant_id)

    project = Generators.Projects.project(owner_ref: tenant_id, name: "seq-conc")
    thread = Engine.open_thread!(tenant_id, project.id, %{title: "seq"}, scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant_id,
          thread_id: thread.id,
          project_id: project.id,
          starting_stage: :shout,
          instruction: "build the thing"
        },
        scope
      )

    # These rows commit -- `:auto` mode is not rolled back. Deleting the run is
    # enough for the events (cascade), but the thread and project are this
    # test's litter too.
    on_exit(fn ->
      Repo.query!("delete from engine_artifacts where run_id = $1", [Ecto.UUID.dump!(run.id)])
      Repo.query!("delete from engine_run_events where run_id = $1", [Ecto.UUID.dump!(run.id)])
      Repo.query!("delete from engine_runs where id = $1", [Ecto.UUID.dump!(run.id)])
      Repo.query!("delete from engine_threads where id = $1", [Ecto.UUID.dump!(thread.id)])
      Repo.query!("delete from hosting_projects where id = $1", [Ecto.UUID.dump!(project.id)])
    end)

    {:ok, run: run, scope: scope}
  end

  @tag subject: "Lagrange.Engine/concurrent-emitters-produce-contiguous-history"
  test "concurrent emitters produce a contiguous history from 1", ctx do
    run_id = ctx.run.id
    scope = ctx.scope
    admitted = length(Engine.list_events_for_run!(run_id, scope))

    results =
      1..@emitters
      |> Task.async_stream(
        fn emitter ->
          for n <- 1..@per_emitter do
            Engine.emit_run_event!(
              %{
                run_id: run_id,
                kind: :verification_attempt,
                payload: %{"emitter" => emitter, "n" => n}
              },
              scope
            ).seq
          end
        end,
        max_concurrency: @emitters,
        timeout: 30_000
      )
      |> Enum.flat_map(fn {:ok, seqs} -> seqs end)

    expected = @emitters * @per_emitter

    # ⚠️ Three assertions, and each rules out a different wrong implementation.
    # "They are all distinct" alone passes for a global sequence; "the count is
    # right" alone passes for a history numbered 7..86; only contiguity from 1
    # says what `FR-025`'s cursor needs.
    assert length(results) == expected
    assert length(Enum.uniq(results)) == expected
    assert Enum.sort(results) == Enum.to_list((admitted + 1)..(admitted + expected))

    # And the same is true of what was persisted, read back independently of
    # what the emitters said they got.
    persisted = Engine.list_events_for_run!(run_id, scope)
    assert Enum.map(persisted, & &1.seq) == Enum.to_list(1..(admitted + expected))

    # The counter and the history agree. If they ever do not, the allocation is
    # handing out numbers that no row carries -- a permanent gap.
    assert Engine.get_run_cursor!(run_id, scope).last_event_seq == admitted + expected
  end
end
