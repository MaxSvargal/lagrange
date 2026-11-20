defmodule Gatehouse.SourceCacheTest do
  # Sync: node_global -- it saves the node's one cache table, whose dirty scans any other test may write first.
  use ExUnit.Case, async: false

  alias Gatehouse.SourceCache

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    source = Path.join(dir, "a.ex")
    File.write!(source, "defmodule A, do: nil\n")
    %{source: source}
  end

  defp scan_file(name) do
    scan = {__MODULE__, name, __MODULE__.module_info(:md5)}

    Path.join(
      SourceCache.store(),
      "#{inspect(__MODULE__)}-#{hash({__MODULE__, name})}-#{hash({scan, Gatehouse.Config.root()})}.etf"
    )
  end

  defp hash(term),
    do: Base.encode16(:crypto.hash(:md5, :erlang.term_to_binary(term)), case: :lower)

  @tag scenario: "verification/FR-902/S1"
  test "saving a scan removes its files under an older module hash and old-format files",
       %{source: source} do
    name = {:superseded, System.unique_integer([:positive])}
    File.mkdir_p!(SourceCache.store())

    stale =
      String.replace(
        scan_file(name),
        ~r/-[0-9a-f]{32}\.etf\z/,
        "-#{String.duplicate("0", 32)}.etf"
      )

    old_format = Path.join(SourceCache.store(), "#{inspect(__MODULE__)}-AbC_d-e.etf")
    File.write!(stale, :erlang.term_to_binary([]))
    File.write!(old_format, :erlang.term_to_binary([]))

    assert SourceCache.fetch(__MODULE__, name, source, fn _ -> :fresh end) == :fresh
    SourceCache.save()

    assert File.exists?(scan_file(name))
    refute File.exists?(stale)
    refute File.exists?(old_format)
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

  @tag scenario: "verification/FR-1181/S1"
  test "a scan file cloned from another tree is not read and ends gone", %{
    source: source,
    tmp_dir: dir
  } do
    name = {:cloned, System.unique_integer([:positive])}
    other = Path.join(dir, "other.ex")
    File.write!(other, "defmodule Other, do: nil\n")
    scan = {__MODULE__, name, __MODULE__.module_info(:md5)}

    cloned =
      Path.join(
        SourceCache.store(),
        "#{inspect(__MODULE__)}-#{hash({__MODULE__, name})}-#{hash(scan)}.etf"
      )

    File.mkdir_p!(SourceCache.store())
    other_hash = :crypto.hash(:sha256, File.read!(other))
    File.write!(cloned, :erlang.term_to_binary([{{scan, other}, other_hash, :stale}]))
    on_exit(fn -> File.rm(scan_file(name)) end)

    assert SourceCache.fetch(__MODULE__, name, source, fn _ -> :fresh end) == :fresh
    assert SourceCache.fetch(__MODULE__, name, other, fn _ -> :rescanned end) == :rescanned
    SourceCache.save()

    refute File.exists?(cloned)

    assert [{{_, ^source}, _, :fresh}, {{_, ^other}, _, :rescanned}] =
             Enum.sort(scan_file(name) |> File.read!() |> :erlang.binary_to_term())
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

  # guards: processes of one run asking for one key share one computation, and a
  # computer that dies hands the key to a waiter (gates/FR-028)
  test "once computes a key one time across the processes of a run" do
    test = self()

    SourceCache.memoized(fn memo ->
      slow = fn key ->
        send(test, {:computed, key})

        receive do
          :go -> key
        end
      end

      tasks =
        for _ <- 1..8 do
          Task.async(fn -> SourceCache.memoized(memo, fn -> SourceCache.once(:k, slow) end) end)
        end

      assert_receive {:computed, :k}, 5000
      waiting(memo, :k, 7)
      Enum.each(tasks, &send(&1.pid, :go))
      results = Task.await_many(tasks)

      assert results == List.duplicate(:k, 8)
      refute_received {:computed, :k}

      dying =
        spawn(fn ->
          SourceCache.memoized(memo, fn ->
            SourceCache.once(:d, fn _ ->
              send(test, :computing)

              receive do
                :never -> :ok
              end
            end)
          end)
        end)

      assert_receive :computing, 5000

      waiter =
        Task.async(fn ->
          SourceCache.memoized(memo, fn -> SourceCache.once(:d, fn _ -> :taken_over end) end)
        end)

      waiting(memo, :d, 1)
      Process.exit(dying, :kill)
      assert Task.await(waiter) == :taken_over
    end)
  end

  # The waiters of `key` in the memo reach `count`; each one waiting is
  # blocked in a receive, so this spins only while they are starting.
  defp waiting(memo, key, count) do
    if :ets.select_count(memo, [{{{:waiting, key, :_}, :_}, [], [true]}]) < count do
      :erlang.yield()
      waiting(memo, key, count)
    end
  end

  # A cache file of the scan as another checkout (another root) left it.
  defp portable_file(name) do
    scan = {__MODULE__, name, __MODULE__.module_info(:md5)}

    Path.join(
      SourceCache.store(),
      "#{inspect(__MODULE__)}-#{hash({__MODULE__, name})}-#{hash(scan)}.etf"
    )
  end

  defp portable(name, path, counter) do
    SourceCache.fetch(
      __MODULE__,
      name,
      path,
      fn source ->
        Agent.update(counter, &[source | &1])
        {:parsed, source}
      end,
      portable: true
    )
  end

  defp parsed(counter), do: counter |> Agent.get(& &1) |> Enum.sort()

  # Saves what `paths` hold, then forgets the in-memory table as a new run would.
  defp first_checkout(name, paths, counter) do
    for path <- paths, do: portable(name, path, counter)
    :ok = SourceCache.save()
    Agent.update(counter, fn _ -> [] end)
    :ets.match_delete(SourceCache, {:_, :_, :_})
  end

  @tag scenario: "gates/FR-034/S1"
  test "a portable scan cloned into another checkout parses nothing", %{
    source: source,
    tmp_dir: dir
  } do
    name = {:portable, System.unique_integer([:positive])}
    counter = start_supervised!({Agent, fn -> [] end})
    clone = Path.join(dir, "clone.ex")
    File.write!(clone, File.read!(source))
    on_exit(fn -> File.rm(portable_file(name)) end)

    first_checkout(name, [source], counter)
    assert {:parsed, _} = portable(name, clone, counter)
    assert parsed(counter) == []
    assert File.exists?(portable_file(name))
  end

  @tag scenario: "gates/FR-034/S2"
  test "in a cloned portable scan an edited file is parsed alone", %{source: source, tmp_dir: dir} do
    name = {:portable_edit, System.unique_integer([:positive])}
    counter = start_supervised!({Agent, fn -> [] end})
    other = Path.join(dir, "b.ex")
    File.write!(other, "defmodule B, do: nil\n")
    on_exit(fn -> File.rm(portable_file(name)) end)

    first_checkout(name, [source, other], counter)
    File.write!(other, "defmodule B, do: 1\n")
    portable(name, source, counter)
    portable(name, other, counter)
    assert parsed(counter) == ["defmodule B, do: 1\n"]
  end

  @tag scenario: "gates/FR-034/S3"
  test "a scan not declared portable reads none of another root's entries", %{
    source: source,
    tmp_dir: dir
  } do
    name = {:per_root, System.unique_integer([:positive])}
    counter = start_supervised!({Agent, fn -> [] end})
    clone = Path.join(dir, "clone.ex")
    File.write!(clone, File.read!(source))
    on_exit(fn -> File.rm(scan_file(name)) end)

    fetch = fn path ->
      SourceCache.fetch(__MODULE__, name, path, fn _ -> Agent.update(counter, &[path | &1]) end)
    end

    fetch.(source)
    :ok = SourceCache.save()
    Agent.update(counter, fn _ -> [] end)
    :ets.match_delete(SourceCache, {:_, :_, :_})
    # The same bytes at another path are a miss: a per-root entry is keyed by path.
    fetch.(clone)
    assert parsed(counter) == [clone]
    refute File.exists?(portable_file(name))
  end

  @tag scenario: "gates/FR-034/S4"
  test "a save drops the portable entry of content no file holds", %{source: source} do
    name = {:portable_stale, System.unique_integer([:positive])}
    counter = start_supervised!({Agent, fn -> [] end})
    on_exit(fn -> File.rm(portable_file(name)) end)

    first_checkout(name, [source], counter)
    File.write!(source, "defmodule A, do: 2\n")
    portable(name, source, counter)
    :ok = SourceCache.save()

    contents = portable_file(name) |> File.read!() |> :erlang.binary_to_term()
    assert [{_, _, {:parsed, "defmodule A, do: 2\n"}}] = contents
  end
end
