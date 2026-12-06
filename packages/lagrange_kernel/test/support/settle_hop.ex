defmodule Lagrange.Platform.Test.SettleTest.Hop do
  @moduledoc "A job that hops between the effects and metering queues; shared by the settle tests."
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

defmodule Lagrange.Platform.Test.SettleTest.Loop do
  @moduledoc "A job that enqueues itself on every run; shared by the settle tests."
  use Oban.Worker, queue: :effects

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    {:ok, _} = Oban.insert(new(%{}))
    :ok
  end
end
