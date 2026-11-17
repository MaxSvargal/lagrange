defmodule Gatehouse.SourceCacheObjectIdTest do
  @moduledoc """
  `Gatehouse.SourceCache.fetch/4` keys a file git lists as tracked and not
  modified by its object id and reads it only on a miss (`verification/FR-1308`).
  A trace of the node's file server shows which files a run reads.
  """
  # Sync: it traces the node's file server, which one tracer at a time can do,
  # and sets the cache directory and project root of the node.
  use ExUnit.Case, async: false

  # protects: verification/FR-1308, a warm scan of an unchanged tracked tree reads none of its files
  # guards: a fetch that reads before the lookup, and an object-id key used for a file git names modified

  alias Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Scan do
    @moduledoc false
    def scan(source), do: byte_size(source)
  end

  # One run: lists the files, scans each and returns `{results, paths read}`.
  defp run(root) do
    Gatehouse.SourceCache.memoized(fn _memo ->
      server = Process.whereis(:file_server_2)
      :erlang.trace(server, true, [:receive])

      results =
        try do
          for rel <- Gatehouse.SourceRules.listed(root, "**/*.ex") do
            {rel, Gatehouse.SourceCache.fetch(Scan, :size, Path.join(root, rel), &Scan.scan/1)}
          end
        after
          :erlang.trace(server, false, [:receive])
        end

      Gatehouse.SourceCache.save()
      {results, reads([])}
    end)
  end

  defp reads(read) do
    receive do
      {:trace, _, :receive, {:"$gen_call", _, {:read_file, path}}} ->
        reads([Path.basename(IO.chardata_to_string(path)) | read])

      {:trace, _, _, _} ->
        reads(read)
    after
      200 -> read |> Enum.filter(&String.ends_with?(&1, ".ex")) |> Enum.sort()
    end
  end

  @tag scenario: "verification/FR-1308/S1"
  test "verification/FR-1308/S1 a cached run on an unchanged tree reads no tracked file",
       %{tmp_dir: dir} do
    root = Path.join(dir, "repo")
    File.mkdir_p!(root)
    files = for i <- 1..50, into: %{}, do: {"lib/f#{i}.ex", "defmodule F#{i} do\nend\n"}
    GitFixture.repo!(root, files)

    Gatehouse.Config.put_override(:cache_dir, Path.join(dir, "cache"))
    Gatehouse.Config.put_override(:root, root)
    on_exit(fn -> Gatehouse.Config.delete_override(:cache_dir) end)
    on_exit(fn -> Gatehouse.Config.delete_override(:root) end)

    {first, reads} = run(root)
    assert length(reads) == 50

    GitFixture.put!(root, "lib/f7.ex", "defmodule F7 do\n  def edited, do: 1\nend\n")
    GitFixture.put!(root, "lib/new.ex", "defmodule New do\nend\n")

    {second, reads} = run(root)
    assert reads == ["f7.ex", "new.ex"]

    fresh = Path.join(dir, "fresh")
    Gatehouse.Config.put_override(:cache_dir, fresh)
    {expected, _} = run(root)
    assert second == expected
    assert second != first
  end
end
