defmodule LagrangeTestKit.IdleDb do
  @moduledoc """
  Counts the repo queries each database-case module's tests run and names the
  modules that ran none (`testing/FR-021`).

  A query counts for a module when it runs in one of its test processes or in
  a process whose `$callers` reach one. While a sync test runs, a query from
  any other process counts for it too, since a sync test shares its
  connection. Queries the case's own setup runs before `track/1` do not count.
  """
  @moduledoc tier: :internal

  @table __MODULE__
  @handler "lagrange-test-kit-idle-db"

  @doc """
  Attaches to each repo's query event and prints the idle modules after the
  suite. On a full run (`LAGRANGE_TEST_FULL_RUN=1`) without partitions, it also
  writes them to `_build/test/idle_db.tsv` in the app dir, a module and its
  file per line, for `Ops.ProductTests.check/2`.
  """
  @spec attach([module()]) :: :ok
  def attach(repos) do
    :ets.new(@table, [:named_table, :public, :set, write_concurrency: true])
    events = for repo <- repos, do: repo.config()[:telemetry_prefix] ++ [:query]
    :telemetry.attach_many(@handler, events, &__MODULE__.handle_event/4, nil)
    app_dir = File.cwd!()
    ExUnit.after_suite(fn _result -> report(app_dir) end)
    :ok
  end

  @doc "Registers the calling test process for `tags.module`; a no-op unless attached."
  @spec track(map()) :: :ok
  def track(%{module: module} = tags) do
    if :ets.whereis(@table) != :undefined do
      test = self()
      :ets.insert_new(@table, {{:module, module}, tags[:file], 0})
      :ets.insert(@table, {{:pid, test}, module})
      if !tags[:async], do: :ets.insert(@table, {:sync, module})

      ExUnit.Callbacks.on_exit(fn ->
        :ets.delete(@table, {:pid, test})
        if !tags[:async], do: :ets.delete(@table, :sync)
      end)
    end

    :ok
  end

  @doc false
  def handle_event(_event, _measurements, _metadata, _config) do
    case owner([self() | Process.get(:"$callers", [])]) do
      nil -> :ok
      module -> :ets.update_counter(@table, {:module, module}, {3, 1})
    end

    :ok
  rescue
    ArgumentError -> :ok
  end

  defp owner([]) do
    case :ets.lookup(@table, :sync) do
      [{:sync, module}] -> module
      [] -> nil
    end
  end

  defp owner([pid | rest]) do
    case :ets.lookup(@table, {:pid, pid}) do
      [{_, module}] -> module
      [] -> owner(rest)
    end
  end

  @doc "The tracked modules that ran no query, as `{module, file}`, sorted."
  @spec idle() :: [{module(), String.t() | nil}]
  def idle do
    @table
    |> :ets.match({{:module, :"$1"}, :"$2", 0})
    |> Enum.map(fn [module, file] -> {module, file} end)
    |> Enum.sort()
  end

  defp report(app_dir) do
    idle = for {module, file} <- idle(), do: {inspect(module), relative(file, app_dir)}

    if idle != [] do
      IO.puts("\nDatabase cases that ran no query (#{length(idle)}); use ExUnit.Case:")
      for {module, file} <- idle, do: IO.puts("  #{module} #{file}")
    end

    if LagrangeTestKit.Env.renamed(System.get_env(), "TEST_FULL_RUN") == "1" and
         is_nil(System.get_env("MIX_TEST_PARTITION")) do
      path = Path.join(app_dir, "_build/test/idle_db.tsv")
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, Enum.map(idle, fn {module, file} -> [module, ?\t, file, ?\n] end))
    end
  end

  defp relative(nil, _app_dir), do: ""
  defp relative(file, app_dir), do: Path.relative_to(file, app_dir)
end
