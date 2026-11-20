defmodule Lagrange.Hosting.StuckStartingTest do
  @moduledoc "A queued start nobody asked for again is withdrawn (`sandbox/FR-323`)."
  use Lagrange.Platform.DataCase, async: true

  import Ecto.Query, only: [from: 2]

  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Workers.AwaitCapacity

  defp starting(minutes_ago) do
    record =
      SandboxRecord
      |> Ash.Changeset.for_create(
        :provision,
        %{
          id: Ash.UUID.generate(),
          owner_ref: "owner-#{System.unique_integer([:positive])}",
          environment_ref: Ash.UUID.generate(),
          template_ref: "stuck",
          mechanism: :elixir,
          memory_limit_mb: 512
        },
        authorize?: false
      )
      |> Ash.create!()
      |> Ash.update!(%{}, action: :mark_starting, authorize?: false)

    set(record, "state_changed_at", minutes_ago)
  end

  defp set(record, column, minutes_ago) do
    Lagrange.Resource.repo().query!(
      "UPDATE hosting_records SET #{column} = $1 WHERE id = $2",
      [DateTime.add(DateTime.utc_now(), -minutes_ago, :minute), record.id]
    )

    record
  end

  defp reload(record), do: Ash.get!(SandboxRecord, record.id, authorize?: false)

  defp job_state(record) do
    id = to_string(record.id)

    Lagrange.Resource.repo().one(
      from(job in Oban.Job,
        where: job.worker == ^inspect(AwaitCapacity) and job.args["sandbox_id"] == ^id,
        order_by: [desc: job.id],
        limit: 1,
        select: job.state
      )
    )
  end

  @tag scenario: "sandbox/FR-323/S1"
  test "a start nobody waits for is withdrawn, and the next request queues a fresh one" do
    record = starting(20) |> set("last_request_at", 16)
    {:ok, _job} = AwaitCapacity.await(record.id)

    assert Placements.withdraw_stale_starts() == 1

    assert %{state: :stopped, failure_detail: "start_withdrawn", failure_reason: nil} =
             reload(record)

    assert job_state(record) == "cancelled"

    reload(record) |> Ash.update!(%{}, action: :mark_starting, authorize?: false)
    assert {:ok, %Oban.Job{state: "scheduled"}} = AwaitCapacity.await(record.id)
  end

  @tag scenario: "sandbox/FR-323/S1"
  test "a start no request ever reached is withdrawn though its wait is queued" do
    record = starting(20)
    {:ok, _job} = AwaitCapacity.await(record.id)

    assert Placements.withdraw_stale_starts() == 1
    assert reload(record).state == :stopped
  end

  @tag scenario: "sandbox/FR-323/S2"
  test "a start a visitor waits for stays queued" do
    record = starting(20) |> set("last_request_at", 2)
    {:ok, _job} = AwaitCapacity.await(record.id)

    assert Placements.withdraw_stale_starts() == 0
    assert reload(record).state == :starting
    assert job_state(record) == "scheduled"
  end

  @tag scenario: "sandbox/FR-323/S3"
  test "a start with no job is withdrawn" do
    record = starting(20) |> set("last_request_at", 2)

    assert Placements.withdraw_stale_starts() == 1
    assert %{state: :stopped, failure_detail: "start_withdrawn"} = reload(record)
  end

  @tag subject: "Lagrange.Hosting.Beam.Placements#withdraw_stale_starts"
  test "the sweep is idempotent and spares a start inside its bound" do
    stale = starting(20)
    fresh = starting(5)

    assert Placements.withdraw_stale_starts() == 1
    assert Placements.withdraw_stale_starts() == 0
    assert reload(stale).state == :stopped
    assert reload(fresh).state == :starting
  end
end
