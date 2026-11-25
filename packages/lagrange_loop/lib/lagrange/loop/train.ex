defmodule Lagrange.Loop.Train do
  @moduledoc """
  The host's train, run by the watch at each tick: it starts the lander
  of the repository's land queue (`coding-loop/FR-155`) when the queue
  holds an entry no one lands (`coding-loop/FR-598`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Gatehouse.OpenSpec.Land.Lock
  alias Lagrange.Loop.Store.Event

  @doc """
  Starts the lander of `root`'s queue through `start` (`fn -> :ok |
  {:error, text} end`) when an entry has no live owner and was not returned
  at its head, no live lander holds the lock, and `land: [auto:]` is not
  false. `:started`, `:idle` or `{:error, text}`, each start recorded.
  """
  @spec lander(Path.t(), keyword(), (-> :ok | {:error, String.t()})) ::
          :started | :idle | {:error, String.t()}
  def lander(root, config, start) do
    %{lander: lander, queue: queue, outcomes: outcomes} = Queue.status(root)

    if config[:land][:auto] == false or lander != nil or
         not Enum.any?(queue, &unlanded?(&1, outcomes)) do
      :idle
    else
      case start.() do
        :ok ->
          record(root, "lander_started", %{"queued" => length(queue)})
          :started

        {:error, text} ->
          record(root, "lander_start_failed", %{"queued" => length(queue), "error" => text})
          {:error, text}
      end
    end
  end

  defp unlanded?(entry, outcomes) do
    not Lock.live?(entry["owner"]) and not returned?(entry, outcomes)
  end

  defp returned?(entry, outcomes) do
    match?(
      %{"outcome" => "failed"},
      outcomes
      |> Enum.filter(&(&1["branch"] == entry["branch"] and &1["head"] == entry["head"]))
      |> List.last()
    )
  end

  defp record(root, kind, data) do
    Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)
  end
end
