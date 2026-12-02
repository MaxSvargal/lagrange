if Mix.env() == :test do
  defmodule Lagrange.Platform.Test do
    use Boundary,
      top_level?: true,
      deps: [Lagrange.Platform.TestSupport, Lagrange.Product],
      dirty_xrefs: [Lagrange.Platform.TestSupport.Notes]

    @moduledoc """
    The platform's test kit (`testing/FR-076`): settles the background jobs a
    test's work left on the platform package's queues in one call.
    """
    @moduledoc tier: :public

    import Ecto.Query, only: [from: 2]

    @surface [
      %{
        entry: {Lagrange.Platform.Test, :settle, 1},
        practice: "drain-once",
        replaces: [:platform_mechanics],
        example: "test/lagrange/test_kit/settle_test.exs"
      }
    ]

    @doc "This kit's rows of the test kit's surface (`testing/FR-055`)."
    @spec surface() :: [map()]
    def surface, do: @surface

    @doc """
    Runs the jobs available on the platform's queues, and the jobs they
    enqueue on any of them, until a pass runs nothing. A job scheduled later
    stays put, and so does a committed job another test's transaction holds.
    Past `deadline_ms:` (5 000 by default) it raises naming each queue with
    jobs left and their workers.
    """
    @spec settle(keyword()) :: :ok
    def settle(opts \\ []) do
      deadline = System.monotonic_time(:millisecond) + Keyword.get(opts, :deadline_ms, 5_000)
      settle(queues(), deadline)
    end

    @doc "The queues the kernel's, billing's and storage's workers declare."
    @spec queues() :: [atom()]
    def queues do
      modules =
        for app <- [:lagrange_kernel, :lagrange_billing, :lagrange_storage],
            {:ok, modules} <- [:application.get_key(app, :modules)],
            do: modules

      for module <- List.flatten(modules),
          Code.ensure_loaded?(module),
          function_exported?(module, :__opts__, 0),
          queue = Keyword.get(module.__opts__(), :queue),
          is_atom(queue),
          uniq: true,
          do: queue
    end

    defp settle(queues, deadline) do
      ran = Enum.reduce(queues, 0, &(&2 + drain(&1)))

      cond do
        ran == 0 -> :ok
        System.monotonic_time(:millisecond) < deadline -> settle(queues, deadline)
        left(queues) == [] -> :ok
        true -> raise left_message(left(queues))
      end
    end

    defp drain(queue) do
      queue
      |> then(&Oban.drain_queue(queue: &1))
      |> Map.values()
      |> Enum.sum()
    end

    defp left(queues) do
      names = Enum.map(queues, &Atom.to_string/1)

      Oban.Repo.all(
        Oban.config(),
        from(j in Oban.Job,
          where: j.state == "available" and j.queue in ^names,
          select: {j.queue, j.worker},
          lock: "FOR UPDATE SKIP LOCKED"
        )
      )
    end

    defp left_message(left) do
      "Lagrange.Platform.Test.settle/1: the deadline passed with jobs left: " <>
        (left
         |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
         |> Enum.sort()
         |> Enum.map_join("; ", fn {queue, workers} ->
           ":#{queue} (#{workers |> Enum.uniq() |> Enum.sort() |> Enum.join(", ")})"
         end))
    end
  end
end
