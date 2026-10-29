defmodule Lagrange.Platform.Test.SettleTest.Hop do
  @moduledoc false
  use Oban.Worker, queue: :effects

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"reply" => reply, "hops" => 0}}) do
    send(reply |> Base.decode64!() |> :erlang.binary_to_term(), :settled)
    :ok
  end

  def perform(%Oban.Job{args: %{"hops" => hops} = args}) do
    queue = if rem(hops, 2) == 0, do: :effects, else: :metering_write
    {:ok, _} = Oban.insert(new(%{args | "hops" => hops - 1}, queue: queue))
    :ok
  end
end

defmodule Lagrange.Platform.Test.SettleTest do
  @moduledoc "`Lagrange.Platform.Test.settle/1`: one call runs a chain of jobs across the platform's queues."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.Test.SettleTest.Hop

  setup do
    Repo.delete_all(Oban.Job)
    :ok
  end

  @tag subject: "Lagrange.Platform.Test.settle/chain-across-two-queues"
  test "a chain of jobs across two queues settles in one call" do
    reply = self() |> :erlang.term_to_binary() |> Base.encode64()
    {:ok, _} = Oban.insert(Hop.new(%{"reply" => reply, "hops" => 3}))

    assert :ok = Lagrange.Platform.Test.settle(deadline_ms: 60_000)
    assert_received :settled
  end

  @tag subject: "Lagrange.Platform.Test.settle/last-pass-past-deadline"
  test "a pass that empties the queues past the deadline settles" do
    reply = self() |> :erlang.term_to_binary() |> Base.encode64()
    {:ok, _} = Oban.insert(Hop.new(%{"reply" => reply, "hops" => 0}))

    assert :ok = Lagrange.Platform.Test.settle(deadline_ms: 0)
    assert_received :settled
  end

  @tag subject: "Lagrange.Platform.Test.settle/scheduled-job-left"
  test "a job scheduled later is left" do
    {:ok, job} = Oban.insert(Hop.new(%{"hops" => 0, "reply" => ""}, schedule_in: 3_600))

    assert :ok = Lagrange.Platform.Test.settle()
    assert Repo.reload!(job).state == "scheduled"
  end
end
