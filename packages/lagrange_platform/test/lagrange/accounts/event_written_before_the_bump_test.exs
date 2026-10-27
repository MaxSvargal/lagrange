defmodule Lagrange.Accounts.EventWrittenBeforeTheBumpTest do
  @moduledoc """
  An `identity_events` row written by
  `ash_events` 0.7.0 is still readable through `Lagrange.Accounts.Event` under
  0.8.1.

  ## Why a fixture row rather than a round trip

  A write-then-read round trip proves only that 0.8 agrees with itself. The
  fault this catches is a changed stored shape that stops existing
  `identity_events` rows decoding. The row below was captured from a live table
  under `ash_events 0.7.0`, column for column, and is inserted with raw SQL so
  no 0.8 code path touches it on the way in.

  `Lagrange.Accounts.Event` declares no encryption, so its `data`,
  `changed_attributes` and `metadata` are plain `jsonb`. Those fields are
  `sensitive?: true`, so the test reads them through the fields, not out of an
  inspected struct.

  ⚠️ Do not refresh the fixture from a current build: a re-captured row is a
  current-version row, and this module then tests nothing.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: unstated -- an identity event stored by an older ash_events still reads back

  require Ash.Query

  alias Lagrange.Accounts.Event
  alias Lagrange.Platform.TestSupport.Generators

  # Captured verbatim from `select * from identity_events` on `ash_events`
  # 0.7.0. The three UUIDs are the binaries PostgreSQL held.
  @id <<1, 160, 160, 68, 185, 204, 126, 162, 165, 137, 196, 170, 15, 78, 214, 197>>
  @record_id <<134, 205, 33, 225, 239, 17, 68, 17, 184, 77, 120, 106, 239, 74, 217, 54>>
  @actor_user_id <<125, 146, 138, 66, 132, 186, 68, 7, 131, 142, 143, 147, 95, 202, 49, 126>>
  @occurred_at ~N[2026-09-14 14:14:13.707957]
  @metadata %{
    "member_user_id" => "6db32868-8b76-4fd8-906e-7a429d989fec",
    "tenant_id" => "d682c462-5a63-4d26-903e-c8836477e766"
  }

  describe "🔒 an event written by ash_events 0.7.0" do
    @tag subject: "Lagrange.Accounts.Event/still-readable-through-resource-under"
    test "is still readable through the resource under 0.8" do
      insert_the_0_7_0_row!()

      event =
        Event
        |> Ash.Query.filter(id == ^Ecto.UUID.load!(@id))
        |> Ash.read_one!(actor: Generators.Accounts.platform_admin())

      assert event.resource == Lagrange.Accounts.Membership
      assert event.action == :withdraw
      assert event.action_type == :destroy
      assert event.record_id == Ecto.UUID.load!(@record_id)
      assert event.actor_user_id == Ecto.UUID.load!(@actor_user_id)
      assert event.version == 1

      # The three jsonb columns 0.8 now marks `sensitive?` -- read as values,
      # not out of an `inspect`, which redacts them.
      assert event.metadata == @metadata
      assert event.data in [nil, %{}]
      assert event.changed_attributes in [nil, %{}]

      assert NaiveDateTime.compare(
               DateTime.to_naive(DateTime.shift_zone!(event.occurred_at, "Etc/UTC")),
               @occurred_at
             ) == :eq
    end
  end

  defp insert_the_0_7_0_row! do
    Lagrange.Platform.TestRepo.query!(
      """
      insert into identity_events
        (id, record_id, resource, action, action_type, data, changed_attributes,
         metadata, occurred_at, actor_user_id, version)
      values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
      """,
      [
        @id,
        @record_id,
        "Elixir.Lagrange.Accounts.Membership",
        "withdraw",
        "destroy",
        %{},
        %{},
        @metadata,
        @occurred_at,
        @actor_user_id,
        1
      ]
    )
  end
end
