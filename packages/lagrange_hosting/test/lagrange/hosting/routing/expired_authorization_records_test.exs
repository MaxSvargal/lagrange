defmodule Lagrange.Hosting.Routing.ExpiredAuthorizationRecordsTest do
  @moduledoc """
  One definition of expired, and the boundary it puts the cutoff on
  (`openspec/changes/authorization-record-expired`).

  ## Why the boundary is the whole test

  `AuthorizationRecord.:expired` filters `occurred_at < cutoff`, strictly. The
  `:prune` destroy does the same, and `expired_count/1` is the oracle
  that grades it -- so if the two ever disagree by one boundary row, the
  retention test goes on passing while measuring a window the prune does not
  delete. Every assertion below is written so that turning `<` into `<=` fails
  it, which is the only inequality error this rule can make.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: fc2ac2a60, the prune and the expired count used two definitions of expired

  alias Lagrange.Hosting.Routing
  alias Lagrange.Hosting.Routing.AuthorizationRecord

  defp record(hostname, occurred_at) do
    Ash.create!(
      AuthorizationRecord,
      %{
        hostname: hostname,
        decision: :refused,
        reason: :unregistered,
        occurred_at: occurred_at
      },
      action: :record,
      authorize?: false
    )
  end

  defp host(prefix), do: "#{prefix}-#{System.unique_integer([:positive])}.example.com"

  describe "the cutoff is exclusive" do
    @tag subject: "Lagrange.Hosting.Routing/record-exactly-cutoff-inside-window"
    test "a record exactly at the cutoff is inside the window" do
      cutoff = DateTime.utc_now()

      at = host("at")
      before = host("before")
      later = host("after")

      # ⚠️ A microsecond apart, because `occurred_at` is `:utc_datetime_usec`
      # and a coarser gap would also pass with a `<=` filter -- the test would
      # then be measuring nothing about the boundary it names.
      record(at, cutoff)
      record(before, DateTime.add(cutoff, -1, :microsecond))
      record(later, DateTime.add(cutoff, 1, :microsecond))

      expired = Routing.expired_authorization_records!(cutoff, authorize?: false)
      hostnames = MapSet.new(expired, & &1.hostname)

      assert MapSet.member?(hostnames, before)

      refute MapSet.member?(hostnames, at),
             "a record exactly at the cutoff was called expired -- the filter is <=, not <"

      refute MapSet.member?(hostnames, later)
    end
  end

  describe "the count and the delete answer the same question" do
    @tag subject: "Lagrange.Hosting.Routing/what-prune-leaves-behind-what-action-calls"
    test "what the prune leaves behind is what the action calls unexpired" do
      record(host("ancient"), DateTime.add(DateTime.utc_now(), -90 * 24 * 60 * 60, :second))
      recent = host("recent")
      record(recent, DateTime.add(DateTime.utc_now(), -2 * 24 * 60 * 60, :second))

      assert AuthorizationRecord.expired_count(30) >= 1

      assert :ok =
               AshOban.Info.oban_scheduled_action(AuthorizationRecord, :prune).worker.perform(
                 %Oban.Job{args: %{}}
               )

      # ⚠️ The point of the change: the count is the delete's oracle, so it must
      # not describe expiry in its own words. If it did, this could pass while
      # the two windows differed.
      assert AuthorizationRecord.expired_count(30) == 0

      assert Enum.any?(
               Routing.list_authorization_records!(authorize?: false),
               &(&1.hostname == recent)
             ),
             "a record inside the window was pruned"
    end

    @tag subject: "Lagrange.Hosting.Routing/shorter-window-expires-more-through-same-action"
    test "a shorter window expires more, through the same action" do
      hostname = host("window")
      record(hostname, DateTime.add(DateTime.utc_now(), -10 * 24 * 60 * 60, :second))

      wide = AuthorizationRecord.expired_count(30)
      narrow = AuthorizationRecord.expired_count(5)

      assert narrow >= wide + 1,
             "a 5-day window did not expire the 10-day-old record a 30-day window kept"
    end
  end
end
