defmodule Lagrange.Engine.Workers.RawStreamSweepTest do
  @moduledoc """
  The retention half of keeping the raw stream (`agents`: *"Keeping the raw undecoded
  stream is a decision, bounded and swept"*).

  ## ⚠️ Two runs, one file each, and the boundary is named

  The sweep's whole content is a discrimination -- expired from fresh -- so a
  test with one run passes against a sweep that deletes everything it finds and
  against one that deletes whatever it is handed. Both runs below keep a
  record; only one is old.

  NON-VACUITY: the sweep reads its work list from the database rather than by
  walking the storage root, which the requirement demands in as many words. So
  the last test writes a file for a run that never asked for a record and
  asserts the sweep leaves it alone -- a directory walk would take it, being
  older than the cutoff and sitting in plain sight.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: agents-transcript requirement: the raw stream is kept by choice, bounded, swept

  alias Lagrange.Engine
  alias Lagrange.Engine.Roles.Model.Delegated.RawStream
  alias Lagrange.Engine.Workspace
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Engine.Workers.RawCaptureSweepWorker

  @eight_days 8 * 24 * 60 * 60

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "raw-stream-sweep")

    {:ok, tenant: tenant, scope: scope, project: project}
  end

  describe "a kept stream is removed after seven days without anyone asking" do
    @tag subject: "Lagrange.Engine.Workers.RawCaptureSweepWorker/expired-record-goes-fresh-stays"
    test "the expired record goes and the fresh one stays", ctx do
      expired = ctx |> run(kept?: true) |> backdate!(@eight_days)
      fresh = run(ctx, kept?: true)

      write_record!(expired)
      write_record!(fresh)

      assert :ok = RawCaptureSweepWorker.perform(%Oban.Job{args: %{}})

      refute File.exists?(record_path(expired))
      assert File.exists?(record_path(fresh))
    end

    @tag subject:
           "Lagrange.Engine.Workers.RawCaptureSweepWorker/run-s-own-decision-left-was-recorded"
    test "the run's own decision is left as it was recorded", ctx do
      expired = ctx |> run(kept?: true) |> backdate!(@eight_days)
      write_record!(expired)

      assert :ok = RawCaptureSweepWorker.perform(%Oban.Job{args: %{}})

      # ⚠️ Still `true`. Someone chose to keep this run's stream, which stays
      # true after the artifact expires -- the column records the decision, the
      # file system answers whether it is still on disk.
      assert Ash.get!(Lagrange.Engine.Run, expired.id, authorize?: false).capture_raw_stream?
    end

    @tag subject: "Lagrange.Engine.Workers.RawCaptureSweepWorker/run-kept-nothing-failure-report"
    test "a run that kept nothing is not a failure to report", ctx do
      expired = ctx |> run(kept?: true) |> backdate!(@eight_days)

      # No file at all: an invocation that never produced one, or an earlier
      # pass that already took it. Sweeping twice must be as quiet as sweeping
      # once.
      assert :ok = RawCaptureSweepWorker.perform(%Oban.Job{args: %{}})
      assert :ok = RawCaptureSweepWorker.perform(%Oban.Job{args: %{}})

      refute File.exists?(record_path(expired))
    end

    @tag subject:
           "Lagrange.Engine.Workers.RawCaptureSweepWorker/run-never-asked-record-keeps-directory-untouched"
    test "a run that never asked for a record keeps its directory untouched", ctx do
      never_asked = ctx |> run(kept?: false) |> backdate!(@eight_days)

      # ⚠️ Old enough, and there to be found -- but the work list is the
      # database's answer, and this run is not on it.
      write_record!(never_asked)

      assert :ok = RawCaptureSweepWorker.perform(%Oban.Job{args: %{}})

      assert File.exists?(record_path(never_asked))
    end
  end

  describe "🔒 the sweep is configured to actually run" do
    @tag subject:
           "Lagrange.Engine.Workers.RawCaptureSweepWorker/window-sweeps-seven-days-change-proposed"
    test "and the window it sweeps to is the seven days the change proposed" do
      assert RawCaptureSweepWorker.retention_days() == 7
    end
  end

  # --- the runs --------------------------------------------------------------

  defp run(ctx, kept?: kept?) do
    thread =
      Engine.open_thread!(
        ctx.tenant.id,
        ctx.project.id,
        %{title: "sweep-#{System.unique_integer([:positive])}"},
        scope: ctx.scope
      )

    run =
      Engine.admit_run!(
        %{
          tenant_id: ctx.tenant.id,
          thread_id: thread.id,
          project_id: ctx.project.id,
          starting_stage: :shout,
          instruction: "sweep me",
          scope_snapshot: %{"tenant_id" => ctx.tenant.id}
        },
        scope: ctx.scope
      )

    # The switch is set from the tenant's default on `admit`, so it is forced
    # here rather than by admitting under two tenants: what this file is about
    # is the sweep, and the defaulting has its own test.
    run
    |> Ecto.Changeset.change(capture_raw_stream?: kept?)
    |> Lagrange.Platform.TestRepo.update!()
  end

  # ⚠️ Ages the row rather than the clock. `:with_expired_capture` compares
  # the run's creation against a cutoff the caller pins, so naming the boundary is
  # the only way to test it without waiting a week.
  defp backdate!(run, seconds),
    do:
      Lagrange.Engine.Test.Generators.Engine.created_at(
        run,
        DateTime.add(DateTime.utc_now(), -seconds, :second)
      )

  # --- the records -----------------------------------------------------------

  defp record_path(run) do
    {:ok, run_path} = Workspace.run_path(%{tenant_ref: run.tenant_id, run_ref: run.id})
    RawStream.legacy_path(run_path)
  end

  defp write_record!(run) do
    path = record_path(run)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, ~s({"type":"system","subtype":"init"}\n))
    path
  end
end
