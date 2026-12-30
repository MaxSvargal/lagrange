defmodule Gatehouse.Tests.RecorderIncrementalTest do
  @moduledoc """
  A file's pass is recorded once its modules finish, before the suite ends,
  so a run stopped later keeps it; a file that fails afterwards loses it
  (`testing/FR-2045`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-2045: a stopped or failed run keeps the passes of the files it finished

  alias Gatehouse.Tests.{Recorder, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp recorder(dir, keys) do
    store = Path.join(dir, "passes")
    run = Path.join(dir, "run-#{System.unique_integer([:positive])}.etf")

    File.write!(
      run,
      :erlang.term_to_binary(%{
        root: dir,
        store: store,
        misses: Path.join(dir, "misses"),
        keys: Map.new(keys, fn {file, key} -> {Path.join(dir, file), key} end)
      })
    )

    {:ok, recorder} = GenServer.start_link(Recorder, run: run)
    {recorder, store}
  end

  defp test_event(module, file, state),
    do:
      {:test_finished,
       %ExUnit.Test{name: :t, module: module, tags: %{file: file}, state: state, time: 1}}

  defp finished(module, file),
    do: {:module_finished, %ExUnit.TestModule{name: module, file: file, state: nil}}

  defp wait_until(fun, tries \\ 40) do
    cond do
      fun.() -> true
      tries == 0 -> false
      true -> Process.sleep(100) && wait_until(fun, tries - 1)
    end
  end

  @tag scenario: "testing/FR-2045/S1"
  test "a passed file is recorded before the suite ends and kept when the run stops",
       %{tmp_dir: dir} do
    file = Path.join(dir, "test/done_test.exs")
    {recorder, store} = recorder(dir, %{"test/done_test.exs" => "key-done"})

    GenServer.cast(recorder, test_event(Done, file, nil))
    GenServer.cast(recorder, finished(Done, file))

    assert wait_until(fn -> Store.passed?(store, "key-done") end)

    GenServer.cast(recorder, {:suite_finished, %{}})
    GenServer.stop(recorder)
    assert Store.passed?(store, "key-done")
  end

  @tag scenario: "testing/FR-2045/S2"
  test "a file that fails after its pass was recorded loses it", %{tmp_dir: dir} do
    file = Path.join(dir, "test/late_test.exs")
    {recorder, store} = recorder(dir, %{"test/late_test.exs" => "key-late"})

    GenServer.cast(recorder, test_event(Late, file, nil))
    GenServer.cast(recorder, finished(Late, file))
    assert wait_until(fn -> Store.passed?(store, "key-late") end)

    GenServer.cast(recorder, test_event(Late, file, {:failed, []}))
    GenServer.cast(recorder, {:suite_finished, %{}})
    GenServer.stop(recorder)
    refute Store.passed?(store, "key-late")
    refute File.exists?(Path.join(dir, "misses")), "a pass this run recorded is no closure miss"
  end

  @tag scenario: "testing/FR-2045/S2"
  test "a pass recorded before the run that now fails is still a closure miss", %{tmp_dir: dir} do
    file = Path.join(dir, "test/stale_test.exs")
    {recorder, store} = recorder(dir, %{"test/stale_test.exs" => "key-stale"})
    Store.record(store, "key-stale")

    GenServer.cast(recorder, test_event(Stale, file, nil))
    GenServer.cast(recorder, finished(Stale, file))
    Process.sleep(1_500)
    GenServer.cast(recorder, test_event(Stale, file, {:failed, []}))
    GenServer.cast(recorder, {:suite_finished, %{}})
    GenServer.stop(recorder)

    assert [miss] = File.ls!(Path.join(dir, "misses"))
    assert File.read!(Path.join([dir, "misses", miss])) == "test/stale_test.exs\n"
  end

  @tag scenario: "testing/FR-2045/S3"
  test "a file whose modules are not all loaded yet waits", %{tmp_dir: dir} do
    file = Path.join(dir, "test/two_test.exs")
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, "defmodule OneOfTwo do\nend\n")
    [{one, _}] = Code.compile_file(file)
    on_exit(fn -> :code.purge(one) && :code.delete(one) end)
    File.write!(file, "defmodule OneOfTwo do\nend\ndefmodule TwoOfTwo do\nend\n")
    {recorder, store} = recorder(dir, %{"test/two_test.exs" => "key-two"})

    GenServer.cast(recorder, test_event(one, file, nil))
    GenServer.cast(recorder, finished(one, file))

    refute wait_until(fn -> Store.passed?(store, "key-two") end, 20)
    GenServer.stop(recorder)
    refute Store.passed?(store, "key-two")
  end

  @tag scenario: "testing/FR-2045/S5"
  test "a module only a string or a quote defines holds no pass back", %{tmp_dir: dir} do
    file = Path.join(dir, "test/holds_test.exs")
    File.mkdir_p!(Path.dirname(file))

    File.write!(file, """
    defmodule Holds do
      @source \"\"\"
      defmodule InAString do
      end
      \"\"\"
      def source, do: {@source, quote(do: defmodule(InAQuote, do: nil))}
    end
    """)

    {recorder, store} = recorder(dir, %{"test/holds_test.exs" => "key-holds"})
    [{module, _}] = Code.compile_file(file)
    on_exit(fn -> :code.purge(module) && :code.delete(module) end)

    GenServer.cast(recorder, test_event(module, file, nil))
    GenServer.cast(recorder, finished(module, file))
    assert wait_until(fn -> Store.passed?(store, "key-holds") end)
    GenServer.stop(recorder)
  end

  @tag scenario: "testing/FR-2045/S4"
  test "a stopped run keeps the times and the skips of the files it finished", %{tmp_dir: dir} do
    timed = Path.join(dir, "test/timed_test.exs")
    skipped = Path.join(dir, "test/skipped_test.exs")

    {recorder, store} =
      recorder(dir, %{"test/timed_test.exs" => "key-timed", "test/skipped_test.exs" => "key-skip"})

    GenServer.cast(recorder, {:module_started, %ExUnit.TestModule{name: Timed, file: timed}})
    GenServer.cast(recorder, test_event(Timed, timed, nil))
    GenServer.cast(recorder, finished(Timed, timed))
    GenServer.cast(recorder, test_event(Skipped, skipped, {:skipped, "not here"}))
    GenServer.cast(recorder, finished(Skipped, skipped))

    assert wait_until(fn -> Store.skipped?(store, "key-skip") end)
    assert wait_until(fn -> Store.passed?(store, "key-timed") end)
    GenServer.stop(recorder)

    assert %{"test/timed_test.exs" => _} = Store.durations(store, :plain)
    assert %{"test/timed_test.exs t" => _} = Store.test_durations(store)
  end

  @tag scenario: "testing/FR-2045/S4"
  test "the end of the suite takes no second sample of a file timed before", %{tmp_dir: dir} do
    file = Path.join(dir, "test/once_test.exs")
    {recorder, store} = recorder(dir, %{"test/once_test.exs" => "key-once"})

    GenServer.cast(recorder, {:module_started, %ExUnit.TestModule{name: Once, file: file}})
    GenServer.cast(recorder, test_event(Once, file, nil))
    GenServer.cast(recorder, finished(Once, file))
    assert wait_until(fn -> Store.passed?(store, "key-once") end)

    rows = fn ->
      for path <- Path.wildcard(Path.join(dir, "*durations*/*")), do: {path, File.read!(path)}
    end

    before = rows.()
    assert before != []
    GenServer.cast(recorder, {:suite_finished, %{}})
    GenServer.stop(recorder)
    assert rows.() == before
  end
end
