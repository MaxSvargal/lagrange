defmodule Lagrange.Promoted.TestTheProductThroughTheKit.Settle do
  @moduledoc "Workers on the platform's queues the `testing/FR-076` graders enqueue."

  def encode(term), do: term |> :erlang.term_to_binary() |> Base.encode64()
  def decode(text), do: text |> Base.decode64!() |> :erlang.binary_to_term()

  def settle(opts), do: apply(Lagrange.Platform.Test, :settle, [opts])
end

defmodule Lagrange.Promoted.TestTheProductThroughTheKit.Settle.First do
  @moduledoc false
  use Oban.Worker, queue: :effects

  alias Lagrange.Promoted.TestTheProductThroughTheKit.Settle

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"reply" => reply} = args}) do
    send(Settle.decode(reply), {:ran, :first})
    {:ok, _} = Oban.insert(Settle.Second.new(args))
    :ok
  end
end

defmodule Lagrange.Promoted.TestTheProductThroughTheKit.Settle.Second do
  @moduledoc false
  use Oban.Worker, queue: :metering_write

  alias Lagrange.Promoted.TestTheProductThroughTheKit.Settle

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"reply" => reply}}) do
    send(Settle.decode(reply), {:ran, :second})
    :ok
  end
end

defmodule Lagrange.Promoted.TestTheProductThroughTheKit.Settle.Forever do
  @moduledoc false
  use Oban.Worker, queue: :effects

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    {:ok, _} = Oban.insert(new(args))
    :ok
  end
end

defmodule Lagrange.Promoted.TestTheProductThroughTheKit.PlatformSettleTest do
  @moduledoc """
  Promoted out of the archived change test-the-product-through-the-kit.

  `testing/FR-076`: `Lagrange.Platform.Test.settle/1` runs the jobs a test left
  on the platform's queues in one call.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Promoted.TestTheProductThroughTheKit.Settle

  describe "chained platform jobs" do
    @describetag scenario: "testing/FR-076/S1"

    test "settle in one call" do
      {:ok, _} = Oban.insert(Settle.First.new(%{"reply" => Settle.encode(self())}))

      assert :ok = Settle.settle([])
      assert_received {:ran, :first}
      assert_received {:ran, :second}
    end
  end

  describe "a scheduled job" do
    @describetag scenario: "testing/FR-076/S2"

    test "stays scheduled" do
      {:ok, job} =
        Oban.insert(Settle.Second.new(%{"reply" => Settle.encode(self())}, schedule_in: 3_600))

      assert :ok = Settle.settle([])
      refute_received {:ran, :second}
      assert Lagrange.Platform.TestRepo.reload!(job).state == "scheduled"
    end
  end

  describe "a job that never finishes" do
    @describetag scenario: "testing/FR-076/S3"

    test "is named when the deadline passes" do
      {:ok, _} = Oban.insert(Settle.Forever.new(%{}))

      error = assert_raise RuntimeError, fn -> Settle.settle(deadline_ms: 200) end
      assert error.message =~ ":effects"
      assert error.message =~ inspect(Settle.Forever)
    end
  end
end
