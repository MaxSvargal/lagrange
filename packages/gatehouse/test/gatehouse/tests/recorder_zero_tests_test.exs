defmodule Gatehouse.Tests.RecorderZeroTestsTest do
  @moduledoc """
  A test file that ran and defines no test is recorded as skipped, and a
  mixed file's duration is stored under the tier of the part that passed
  (`testing/FR-1510`, `testing/FR-1511`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1510: a file with no test is not selected again while its key stands

  alias Gatehouse.Tests.{Recorder, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Casts `events` at a recorder over a run whose file keys name `keys`.
  defp record(dir, keys, events) do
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
    for event <- events, do: GenServer.cast(recorder, event)
    GenServer.cast(recorder, {:suite_finished, %{}})
    GenServer.stop(recorder)
    store
  end

  @tag scenario: "testing/FR-1510/S1"
  test "a file with no test is recorded as skipped", %{tmp_dir: dir} do
    file = Path.join(dir, "test/empty_test.exs")

    store =
      record(dir, %{"test/empty_test.exs" => "key-empty"}, [
        {:module_started, %ExUnit.TestModule{name: Empty, file: file}},
        {:module_finished, %ExUnit.TestModule{name: Empty, file: file, tests: [], state: nil}}
      ])

    assert Store.skipped?(store, "key-empty")
    refute Store.passed?(store, "key-empty")
  end

  @tag scenario: "testing/FR-1510/S1"
  test "a module that failed is not recorded as a skip", %{tmp_dir: dir} do
    file = Path.join(dir, "test/broken_test.exs")

    store =
      record(dir, %{"test/broken_test.exs" => "key-broken"}, [
        {:module_finished,
         %ExUnit.TestModule{name: Broken, file: file, tests: [], state: {:failed, []}}}
      ])

    refute Store.skipped?(store, "key-broken")
  end

  @tag scenario: "testing/FR-1511/S3"
  test "an excluded part does not set the tier", %{tmp_dir: dir} do
    file = Path.join(dir, "test/mixed_test.exs")

    test = fn name, tags, state ->
      %ExUnit.Test{
        name: name,
        module: Mixed,
        tags: Map.put(tags, :file, file),
        state: state,
        time: 5
      }
    end

    store =
      record(dir, %{"test/mixed_test.exs" => "key-mixed"}, [
        {:module_started, %ExUnit.TestModule{name: Mixed, file: file}},
        {:test_finished, test.(:plain, %{}, nil)},
        {:test_finished, test.(:global, %{machine_global: true}, {:excluded, "machine_global"})},
        {:module_finished, %ExUnit.TestModule{name: Mixed, file: file, state: nil}}
      ])

    assert Map.has_key?(Store.durations(store, :plain), "test/mixed_test.exs")
    refute Map.has_key?(Store.durations(store, :machine_global), "test/mixed_test.exs")
  end
end
