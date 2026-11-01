defmodule LagrangeTestKit.PoolWaits do
  @moduledoc """
  Records the tests that waited 500 ms or more for a repo connection, and the
  checkouts dropped, and prints one line per starved repo after the suite
  (`testing/FR-062`). A query counts for the root of its `$callers`.
  """
  @moduledoc tier: :internal

  @table __MODULE__
  @handler "lagrange-test-kit-pool-waits"
  @threshold_ms 500

  @doc "Attaches to each repo's query event and prints the starved repos after the suite."
  @spec attach([module()]) :: :ok
  def attach(repos) do
    :ets.new(@table, [:named_table, :public, :set, write_concurrency: true])
    events = for repo <- repos, do: repo.config()[:telemetry_prefix] ++ [:query]
    :telemetry.attach_many(@handler, events, &__MODULE__.handle_event/4, nil)
    ExUnit.after_suite(fn _result -> Enum.each(repos, &report/1) end)
    :ok
  end

  @doc false
  def handle_event(_event, measurements, %{repo: repo} = metadata, _config) do
    waited = System.convert_time_unit(measurements[:queue_time] || 0, :native, :millisecond)
    if waited >= @threshold_ms, do: record_wait({:wait, repo, root()}, waited)

    with {:error, %DBConnection.ConnectionError{}} <- metadata[:result],
         do: :ets.update_counter(@table, {:dropped, repo}, 1, {{:dropped, repo}, 0})

    :ok
  rescue
    ArgumentError -> :ok
  end

  defp root, do: List.last([self() | Process.get(:"$callers", [])])

  defp record_wait(key, waited) do
    case :ets.lookup(@table, key) do
      [{_key, longest}] when longest >= waited -> :ok
      _ -> :ets.insert(@table, {key, waited})
    end
  end

  @doc "The report line for `repo`, or `nil` when nothing waited or dropped."
  @spec line(module()) :: String.t() | nil
  def line(repo) do
    waits = @table |> :ets.match({{:wait, repo, :_}, :"$1"}) |> List.flatten()

    dropped =
      case :ets.lookup(@table, {:dropped, repo}) do
        [{_key, count}] -> count
        [] -> 0
      end

    if waits != [] or dropped > 0 do
      size = repo.config()[:pool_size]
      max_cases = ExUnit.configuration()[:max_cases]

      "pool #{inspect(repo)}: #{size} connections (#{sizing(size, max_cases)}); " <>
        "#{length(waits)} #{plural(length(waits), "test")} waited for a connection, " <>
        "longest #{Enum.max(waits, fn -> 0 end)} ms; #{dropped} #{plural(dropped, "checkout")} dropped"
    end
  end

  defp sizing(size, max_cases) when size > max_cases,
    do: "max_cases #{max_cases} + reserve #{size - max_cases}"

  defp sizing(_size, max_cases), do: "max_cases #{max_cases}, LAGRANGE_TEST_POOL_SIZE"

  defp plural(1, word), do: word
  defp plural(_count, word), do: word <> "s"

  defp report(repo) do
    if line = line(repo), do: IO.puts("\n" <> line)
  end
end
