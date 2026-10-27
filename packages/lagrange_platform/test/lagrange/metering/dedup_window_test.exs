defmodule Lagrange.Metering.DedupWindowTest do
  @moduledoc """
  A re-report arriving outside the deduplication window is a distinguishable
  condition, not silently new consumption.

  The window is stated in `Lagrange.Metering.Bounds`. A re-report arriving
  outside it is neither admitted nor rejected; the outcome must be
  **distinguishable**, so the caller can tell that it happened.

  ## The window is measured against `inserted_at`, not `occurred_at`

  ⚠️ `occurred_at` is caller-supplied, so a window measured against it is
  defeated by reporting an old timestamp: double-billing by supplying a field.

  `inserted_at` is a `create_timestamp` the platform writes: "how long since
  **we** first recorded this unit", which no caller can influence.

  ## Why the late re-report is still collapsed, not admitted

  The identity `unique_consumption_unit` is a database constraint. A late
  re-report of the same `source_event_id` **cannot** be inserted as a second
  row regardless of what this action decides — the unique index refuses it.

  So the choice is not "collapse or insert"; it is "collapse silently or
  collapse visibly". `FR-025c` requires visibly.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: unstated -- a re-report outside the dedup window is flagged, and never billed twice

  alias Lagrange.Metering.Bounds
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    %{
      actor: Generators.Accounts.platform_admin(),
      tenant_ref: "tenant-#{System.unique_integer([:positive])}"
    }
  end

  describe "🔒 a re-report inside the window is collapsed (FR-025)" do
    @tag subject: "Lagrange.Metering/second-report-create-second-row"
    test "the second report does not create a second row", ctx do
      attrs = report(ctx)

      {:ok, first} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)
      {:ok, second} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)

      assert first.id == second.id
      assert second.__metadata__.upsert_action == :update
    end

    @tag subject: "Lagrange.Metering/reported-collapse-fresh-insert"
    test "and is reported as a collapse, not as a fresh insert", ctx do
      attrs = report(ctx)

      {:ok, first} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)
      assert first.__metadata__.upsert_action == :insert

      {:ok, second} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)
      assert second.__metadata__.upsert_action == :update
    end
  end

  describe "🔒 a re-report outside the window is distinguishable (FR-025c)" do
    @tag subject: "Lagrange.Metering/late-re-report-flagged-rather"
    test "a late re-report is flagged rather than silently collapsed", ctx do
      attrs = report(ctx)
      {:ok, first} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)

      # Age the row past the window by rewriting the platform's own timestamp.
      # ⚠️ Done in SQL because `inserted_at` is a `create_timestamp` and cannot
      # be set through the action -- which is the property that makes it
      # trustworthy in the first place.
      age_row(first.id, Bounds.deduplication_window_ms() + 60_000)

      {:ok, late} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)

      assert late.id == first.id,
             "the identity is a unique index; a late re-report cannot become a second row"

      assert Lagrange.Metering.late_rereport?(late), """
      a re-report arriving outside the stated deduplication window was collapsed
      silently. FR-025c requires it be "a distinguishable condition rather than
      silently admitting it as new consumption" -- and a caller that cannot tell
      has no way to investigate why a unit was reported a week late.
      """
    end

    @tag subject: "Lagrange.Metering/re-report-inside-window-flagged"
    test "a re-report inside the window is NOT flagged", ctx do
      # ⚠️ The positive control. Without it, `late_rereport?/1` returning true
      # for everything passes the test above while making the flag meaningless.
      attrs = report(ctx)
      {:ok, _} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)
      {:ok, prompt} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)

      refute Lagrange.Metering.late_rereport?(prompt)
    end

    @tag subject: "Lagrange.Metering/first-report-never-flagged-late"
    test "a first report is never flagged as a late re-report", ctx do
      {:ok, first} = Lagrange.Metering.record_consumption(report(ctx), actor: ctx.actor)
      refute Lagrange.Metering.late_rereport?(first)
    end

    @tag subject: "Lagrange.Metering/late-re-report-still-change"
    test "the late re-report still does not change the billed amount", ctx do
      # FR-025's guarantee must survive FR-025c's flag. Flagging a late
      # re-report is a signal to an operator, not permission to re-bill.
      attrs = report(ctx)
      {:ok, first} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)
      age_row(first.id, Bounds.deduplication_window_ms() + 60_000)

      {:ok, _late} =
        Lagrange.Metering.record_consumption(%{attrs | quantity: Decimal.new(999)},
          actor: ctx.actor
        )

      {:ok, reloaded} = Ash.get(Lagrange.Metering.ConsumptionRecord, first.id, actor: ctx.actor)

      assert Decimal.equal?(reloaded.quantity, attrs.quantity), """
      a late re-report overwrote the original quantity. FR-025 requires a
      duplicate never change what was billed; FR-025c only requires it be
      visible.
      """
    end
  end

  describe "🔒 the window is measured on a field the caller cannot supply" do
    @tag subject: "Lagrange.Metering/old-occurred-make-fresh-report"
    test "⚠️ an old occurred_at does not make a fresh report look late", ctx do
      # THE attack this window exists to prevent. `occurred_at` is accepted on
      # the action, so if the window were measured against it a caller could
      # report a duplicate with a backdated timestamp, have it judged "outside
      # the window", and -- under any implementation that admitted late
      # re-reports as new consumption -- be billed twice.
      #
      # Here it must simply be an ordinary duplicate.
      attrs = %{report(ctx) | occurred_at: DateTime.add(DateTime.utc_now(), -365, :day)}

      {:ok, first} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)
      {:ok, second} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)

      assert first.id == second.id

      refute Lagrange.Metering.late_rereport?(second), """
      a caller-supplied `occurred_at` one year old made a same-second duplicate
      look like a late re-report. The window must be measured against
      `inserted_at`, which the platform writes and no caller can influence.
      """
    end
  end

  defp report(ctx) do
    %{
      source: "delegated_cli",
      source_event_id: "evt-#{System.unique_integer([:positive])}",
      key_origin: :backend_reported,
      tenant_ref: ctx.tenant_ref,
      quantity: Decimal.new(100),
      unit: :input_tokens,
      backend_kind: :delegated_cli,
      funding_source: :platform_supplied,
      measurement: :self_reported,
      occurred_at: DateTime.utc_now(),
      period_start: ~U[2026-08-01 00:00:00.000000Z],
      period_end: ~U[2026-09-01 00:00:00.000000Z]
    }
  end

  describe "🔒 the writer notices a late re-report (T100)" do
    @tag subject: "Lagrange.Metering/meteringwriter-emits-alert-window-exceeded"
    test "MeteringWriter emits an alert when the window is exceeded", ctx do
      # ⚠️ Written because `late_rereport?/1` had NO production caller. A
      # distinguishable condition that nothing distinguishes is the same
      # silence FR-025c exists to remove -- the flag was correct and unread.
      attach()
      attrs = report(ctx)

      {:ok, first} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)
      age_row(first.id, Bounds.deduplication_window_ms() + 60_000)

      assert :ok = perform_write(attrs)

      assert_receive {:late_rereport, measurements, metadata}
      assert metadata.source_event_id == attrs.source_event_id
      assert measurements.window_ms == Bounds.deduplication_window_ms()
    end

    @tag subject: "Lagrange.Metering/stays-quiet-window-re-report"
    test "and stays quiet for an in-window re-report", ctx do
      # The positive control for the caller, mirroring the one on the flag.
      attach()
      attrs = report(ctx)

      {:ok, _} = Lagrange.Metering.record_consumption(attrs, actor: ctx.actor)
      assert :ok = perform_write(attrs)

      refute_receive {:late_rereport, _, _}, 100
    end

    @tag subject: "Lagrange.Metering/stays-quiet-first-write"
    test "and stays quiet for a first write", ctx do
      attach()
      assert :ok = perform_write(report(ctx))
      refute_receive {:late_rereport, _, _}, 100
    end
  end

  defp perform_write(attrs) do
    %{args: args} = Lagrange.Metering.Workers.MeteringWriter.new_unit(attrs).changes

    Lagrange.Metering.Workers.MeteringWriter.perform(%Oban.Job{
      args: args,
      attempt: 1,
      max_attempts: 5
    })
  end

  defp attach do
    test_pid = self()

    [event] =
      Enum.filter(
        Lagrange.Metering.Workers.MeteringWriter.events(),
        &(List.last(&1) == :late_rereported)
      )

    :telemetry.attach(
      "late-rereport-#{System.unique_integer([:positive])}",
      event,
      fn _event, measurements, metadata, _config ->
        send(test_pid, {:late_rereport, measurements, metadata})
      end,
      nil
    )
  end

  defp age_row(id, by_ms) do
    {:ok, _} =
      Lagrange.Platform.TestRepo.query(
        "UPDATE consumption_records SET inserted_at = inserted_at - ($2 || ' milliseconds')::interval WHERE id = $1",
        [Ecto.UUID.dump!(id), to_string(by_ms)]
      )
  end
end
