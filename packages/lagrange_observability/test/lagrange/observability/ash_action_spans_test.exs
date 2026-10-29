defmodule Lagrange.AshActionSpansTest do
  @moduledoc """
  Ash emits its own `:telemetry` spans around every action, with no
  configuration required (`Ash.Tracer.telemetry_span/4`, always executed
  regardless of whether a tracer module is configured -- see
  `deps/ash/lib/ash/tracer/tracer.ex`). This attaches to that span and
  confirms it fires for a real action run, so `name-every-event-once`'s task
  4 (auditing the 29 hand-emitted sites against what Ash already reports) has
  a MEASURED answer to "does Ash actually emit this" rather than an assumed
  one.

  The event name is `[:ash, <domain short name>, <action-type>, :start |
  :stop]` -- for a generic (non-CRUD) action it is `:action`, for a plain
  read it is `:read` (`ash/lib/ash/actions/action.ex:75`,
  `ash/lib/ash/actions/read/read.ex`). `Lagrange.Accounts`'s domain short name
  is `:accounts` (`Ash.Domain.Info.short_name/1`, unset in the domain so it
  falls back to `default_short_name/0`, the downcased final module segment).

  `get_user_by_email/1` is used as the probe because it is a plain `:read`
  action reachable with no fixture: a lookup for an email nothing created
  still runs the full action pipeline (and its span) before returning
  `{:error, %Ash.Error.Query.NotFound{}}`.

  ## The handler filters, because `:telemetry` handlers are VM-wide

  MEASURED 2026-09-14 in a `mix prepush`: this failed with
  `left: Lagrange.Accounts.Invitation`. A handler attached here fires for every
  `:accounts` read in the whole node, so under `async: true` the first
  `[:ash, :accounts, :read, :start]` in this mailbox belongs to whichever test
  happened to read first -- and `assert_receive` takes the first match, not
  this test's. Detaching on exit does not help; the race is inside the test.
  So the filter lives in the handler, where the metadata that identifies the
  span is already in hand, and the mailbox only ever holds our own action.
  """
  use Lagrange.Observability.DataCase, async: true
  # guards: telemetry audit: every Ash action run emits Ash's own telemetry span

  @probe_action :get_by_email
  @probe_resource Lagrange.Accounts.User

  @tag subject: "Lagrange.Observability/read-action-produces-ash-telemetry"
  test "a read action produces an Ash telemetry span" do
    handler = "ash-action-span-#{System.unique_integer([:positive])}"
    test_pid = self()

    :telemetry.attach_many(
      handler,
      [[:ash, :accounts, :read, :start], [:ash, :accounts, :read, :stop]],
      fn
        event,
        measurements,
        %{resource: @probe_resource, action: @probe_action} = metadata,
        pid ->
          send(pid, {event, measurements, metadata})

        _event, _measurements, _metadata, _pid ->
          :ok
      end,
      test_pid
    )

    on_exit(fn -> :telemetry.detach(handler) end)

    Lagrange.Accounts.get_user_by_email(
      "nobody-#{System.unique_integer([:positive])}@example.com"
    )

    assert_receive {[:ash, :accounts, :read, :start], %{system_time: _}, metadata}
    assert metadata.resource == @probe_resource
    assert metadata.action == @probe_action

    assert_receive {[:ash, :accounts, :read, :stop], %{duration: duration}, metadata}
    assert is_integer(duration)
    assert metadata.resource == @probe_resource
  end
end
