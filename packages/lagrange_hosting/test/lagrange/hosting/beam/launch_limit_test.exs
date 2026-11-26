defmodule Lagrange.Hosting.Beam.LaunchLimitTest do
  @moduledoc """
  A gateway takes at most `:launch_limit` launches at once, an answered launch
  holding its slot for the ten-second pressure window, and the waits behind it
  wake when its slot frees.
  """
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog
  import Ecto.Query, only: [from: 2]
  import LagrangeTestKit.Config, only: [with_config: 2]
  # protects: a gateway takes at most :launch_limit launches at once

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Workers.AwaitCapacity

  defmodule PlacedMechanism do
  end

  setup do
    limit(2)
    %{gateway: gateway(4096)}
  end

  defp limit(n) do
    with_config(:lagrange_hosting, [
      {Placements,
       mechanisms: [PlacedMechanism], admission_wait_ms: 0, pressure_limit: nil, launch_limit: n}
    ])
  end

  defp gateway(memory_total_mb) do
    Gateway
    |> Ash.Changeset.for_create(
      :register,
      %{
        node_name: "gw-#{System.unique_integer([:positive])}",
        max_sandboxes: 10,
        memory_total_mb: memory_total_mb,
        hardening_available: true
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
    |> Ash.update!()
  end

  defp record(state) do
    provisioned =
      SandboxRecord
      |> Ash.Changeset.for_create(
        :provision,
        %{
          id: Ash.UUID.generate(),
          owner_ref: "owner-#{System.unique_integer([:positive])}",
          environment_ref: Ash.UUID.generate(),
          template_ref: "launch-limit",
          mechanism: :launch_limit,
          memory_limit_mb: 512
        },
        authorize?: false
      )
      |> Ash.create!()

    case state do
      :provisioning -> provisioned
      :starting -> mark(provisioned, :mark_starting)
    end
  end

  defp mark(record, :mark_running),
    do: Ash.update!(record, %{address: "127.0.0.1:1"}, action: :mark_running, authorize?: false)

  defp mark(record, :mark_failed) do
    Ash.update!(record, %{reason: :mechanism_error, detail: "launch failed"},
      action: :mark_failed,
      authorize?: false
    )
  end

  defp mark(record, action), do: Ash.update!(record, %{}, action: action, authorize?: false)

  defp place(record) do
    capture_log(fn ->
      send(
        self(),
        {:placed,
         Placements.place(PlacedMechanism, %ExSandbox.Sandbox{
           id: record.id,
           owner_ref: record.owner_ref,
           template_ref: "launch-limit",
           memory_limit_mb: 512
         })}
      )
    end)

    assert_received {:placed, result}
    result
  end

  defp placed_ago(record, seconds) do
    at = DateTime.add(DateTime.utc_now(), -seconds * 1000, :millisecond)

    Lagrange.Resource.repo().update_all(
      from(p in "hosting_beam_placements",
        where: p.sandbox_id == ^to_string(record.id) and p.active == true
      ),
      set: [placed_at: at]
    )

    at
  end

  defp launching(n), do: for(_ <- 1..n, do: record(:starting)) |> Enum.map(&placed!/1)

  defp placed!(record) do
    assert {:ok, %ExSandbox.Sandbox{}} = place(record)
    record
  end

  defp reserved(gateway), do: Ash.get!(Gateway, gateway.id, authorize?: false).memory_reserved_mb

  defp wait_job(record) do
    {:ok, _job} = AwaitCapacity.await(record.id)
    job(record)
  end

  defp job(record) do
    worker = inspect(AwaitCapacity)
    id = to_string(record.id)

    Lagrange.Resource.repo().one!(
      from(job in Oban.Job, where: job.worker == ^worker and job.args["sandbox_id"] == ^id)
    )
  end

  describe "sandbox/FR-343/S1: a burst of launches is spread out" do
    test "a gateway with two starts under way has no room for a third", %{gateway: gateway} do
      launching(2)

      assert {:error, :no_capacity} = place(record(:starting))
      refute Placements.room_for?(512)
      assert reserved(gateway) == 1024
    end

    test "a browser run waits behind the launches too" do
      launching(2)

      browser = %ExSandbox.Sandbox{
        id: Ash.UUID.generate(),
        owner_ref: "browser",
        template_ref: "browser",
        memory_limit_mb: 512
      }

      capture_log(fn ->
        assert {:error, :no_capacity} = Placements.admit(PlacedMechanism, browser)
      end)
    end

    test "a provision, whose record has not started, is not held" do
      launching(2)
      assert {:ok, %ExSandbox.Sandbox{}} = place(record(:provisioning))
    end

    test "no limit takes every start" do
      limit(nil)
      launching(2)
      assert {:ok, %ExSandbox.Sandbox{}} = place(record(:starting))
      assert Placements.room_for?(512)
    end
  end

  describe "sandbox/FR-343/S2: an ended launch lets the next one in" do
    test "a launch answered past its window frees its slot and wakes the wait at once" do
      [first, _second] = launching(2)
      waiting = record(:starting)
      assert {:error, :no_capacity} = place(waiting)
      refute job_due?(wait_job(waiting))

      placed_ago(first, 12)
      :ok = Placements.launched(mark(first, :mark_running).id)

      assert job_due?(job(waiting))
      assert {:ok, %ExSandbox.Sandbox{}} = place(waiting)
    end
  end

  describe "sandbox/FR-343/S3: a failed launch frees its slot" do
    test "a launch released and failed no longer counts" do
      [first, _second] = launching(2)
      waiting = record(:starting)
      assert {:error, :no_capacity} = place(waiting)

      :ok = Placements.release(PlacedMechanism, first.id, 512)
      mark(first, :mark_failed)

      assert {:ok, %ExSandbox.Sandbox{}} = place(waiting)
    end
  end

  describe "sandbox/FR-343/S4: a fast launch holds its slot for the pressure window" do
    test "an answer two seconds in holds the slot until ten seconds" do
      [first, _second] = launching(2)
      waiting = record(:starting)
      job = wait_job(waiting)

      at = placed_ago(first, 2)
      :ok = Placements.launched(mark(first, :mark_running).id)

      assert {:error, :no_capacity} = place(waiting)
      refute Placements.room_for?(512)

      window_end = DateTime.add(at, 10, :second)
      asked = DateTime.utc_now()
      recheck = Placements.recheck_in(30)
      answered = DateTime.utc_now()
      # the seconds left in the window, rounded up, between the two readings
      assert recheck * 1_000 > DateTime.diff(window_end, answered, :millisecond)
      assert (recheck - 1) * 1_000 <= DateTime.diff(window_end, asked, :millisecond)

      woken = job(waiting)
      refute job_due?(woken)
      assert DateTime.before?(woken.scheduled_at, job.scheduled_at)
      assert abs(DateTime.diff(woken.scheduled_at, window_end, :millisecond)) <= 1_000

      placed_ago(first, 10)
      assert {:ok, %ExSandbox.Sandbox{}} = place(waiting)
    end

    test "a wait with no answered launch rechecks at its default" do
      launching(2)
      assert Placements.recheck_in(30) == 30
    end
  end

  defp job_due?(job),
    do: job.state == "available" or not DateTime.after?(job.scheduled_at, DateTime.utc_now())
end
