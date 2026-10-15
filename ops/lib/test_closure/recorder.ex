defmodule Ops.TestClosure.Recorder do
  @moduledoc """
  The ExUnit formatter that records passes (`testing/FR-003`) and reports
  closure misses (`testing/FR-004`). `AXONN_TEST_PASSES` names the run file
  `mix test.affected` and `mix test.lanes --full` write: the store, each test
  file's key computed before the run, and the directory misses go to.

  A file is recorded when the suite finished, at least one of its tests
  passed, none failed and none is tagged `machine_global`.
  """
  use GenServer

  @doc "Adds the recorder to ExUnit's formatters when `AXONN_TEST_PASSES` is set."
  def attach do
    if !Code.ensure_loaded?(Ops.TestClosure.Store) do
      Code.require_file("../test_closure.ex", __DIR__)
    end

    if System.get_env("AXONN_TEST_PASSES") do
      formatters = ExUnit.configuration()[:formatters] || [ExUnit.CLIFormatter]
      ExUnit.configure(formatters: formatters ++ [__MODULE__])
    end

    :ok
  end

  @impl GenServer
  def init(_opts) do
    run = "AXONN_TEST_PASSES" |> System.fetch_env!() |> File.read!() |> :erlang.binary_to_term()
    {:ok, %{run: run, files: %{}, interrupted?: false}}
  end

  @impl GenServer
  def handle_cast({:test_finished, %ExUnit.Test{tags: tags, state: state}}, acc) do
    {:noreply, note(acc, tags[:file], outcome(state), tags[:machine_global])}
  end

  def handle_cast({:module_finished, %ExUnit.TestModule{file: file, state: {:failed, _}}}, acc) do
    {:noreply, note(acc, file, :failed, false)}
  end

  def handle_cast({:sigquit, _}, acc), do: {:noreply, %{acc | interrupted?: true}}

  def handle_cast({:suite_finished, _times}, %{interrupted?: false} = acc) do
    finish(acc)
    {:noreply, acc}
  end

  def handle_cast(_event, acc), do: {:noreply, acc}

  defp outcome(nil), do: :passed
  defp outcome({:failed, _}), do: :failed
  defp outcome({:invalid, _}), do: :failed
  defp outcome(_skipped_or_excluded), do: :skipped

  defp note(acc, nil, _outcome, _machine_global), do: acc

  defp note(acc, file, outcome, machine_global) do
    file = Path.expand(file)
    entry = Map.get(acc.files, file, %{passed: 0, failed: 0, skipped: 0, machine_global: false})

    entry =
      entry
      |> Map.update!(outcome, &(&1 + 1))
      |> Map.update!(:machine_global, &(&1 or machine_global in [true, "true"]))

    %{acc | files: Map.put(acc.files, file, entry)}
  end

  defp finish(%{run: run, files: files}) do
    store = run.store

    failed_keys =
      for {file, %{failed: failed}} <- files, failed > 0, key = run.keys[file], do: {file, key}

    misses = Ops.TestClosure.Store.misses(store, Enum.map(failed_keys, &elem(&1, 1)))

    missed =
      for {file, key} <- failed_keys, key in misses, do: Path.relative_to(file, run.root)

    if missed != [] do
      File.mkdir_p!(run.misses)
      path = Path.join(run.misses, "#{System.unique_integer([:positive])}-#{:os.getpid()}")
      File.write!(path, Enum.map(missed, &[&1, ?\n]))
    end

    for {file, entry} <- files,
        entry.failed == 0,
        entry.passed > 0,
        not entry.machine_global,
        key = run.keys[file] do
      Ops.TestClosure.Store.record(store, key)
    end
  end
end
