defmodule Gatehouse.SourceCacheTest do
  # Sync: node_global -- it saves the node's one cache table, whose dirty scans any other test may write first.
  use ExUnit.Case, async: false

  alias Gatehouse.SourceCache

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    source = Path.join(dir, "a.ex")
    File.write!(source, "defmodule A, do: nil\n")
    %{source: source}
  end

  defp scan_file(name) do
    scan = {__MODULE__, name, __MODULE__.module_info(:md5)}
    hash = Base.url_encode64(:crypto.hash(:md5, :erlang.term_to_binary(scan)), padding: false)
    Path.join(SourceCache.store(), "#{inspect(__MODULE__)}-#{hash}.etf")
  end

  @tag subject: "Gatehouse.SourceCache.fetch/4/dead-loader-is-taken-over"
  test "a scan whose loader died is loaded by the next fetch", %{source: source} do
    name = {:dead_loader, System.unique_integer()}
    assert SourceCache.fetch(__MODULE__, :warm, source, fn _ -> :warm end) == :warm

    {loader, ref} = spawn_monitor(fn -> :ok end)
    assert_receive {:DOWN, ^ref, :process, ^loader, _}
    scan = {__MODULE__, name, __MODULE__.module_info(:md5)}
    :ets.insert(SourceCache, {{:loading, scan}, loader, nil})

    waiter =
      Task.async(fn -> SourceCache.fetch(__MODULE__, name, source, fn _ -> :waiter end) end)

    result = Task.yield(waiter, 2_000) || Task.shutdown(waiter, :brutal_kill)
    assert result == {:ok, :waiter}
  end

  @tag subject: "Gatehouse.SourceCache.save/0/drops-rows-of-removed-files"
  test "a saved scan keeps the rows of files that exist and drops the rest", %{
    source: source,
    tmp_dir: dir
  } do
    name = {:pruned, System.unique_integer()}
    gone = Path.join(dir, "gone.ex")
    File.write!(gone, "defmodule Gone, do: nil\n")

    assert SourceCache.fetch(__MODULE__, name, source, fn _ -> :kept end) == :kept
    assert SourceCache.fetch(__MODULE__, name, gone, fn _ -> :gone end) == :gone
    File.rm!(gone)
    :ok = SourceCache.save()
    on_exit(fn -> File.rm(scan_file(name)) end)

    assert [{{_, ^source}, _, :kept}] =
             name |> scan_file() |> File.read!() |> :erlang.binary_to_term()
  end
end
