defmodule Gatehouse.SourceCacheObjectIdTest do
  @moduledoc """
  `Gatehouse.SourceCache.fetch/4` keys a file git lists as tracked and not
  modified by its object id and reads it only on a miss (`verification/FR-1308`).
  A trace of the node's file server, in a trace session of the test's own,
  shows which files under the test's root a run reads.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1308, a warm scan of an unchanged tracked tree reads none of its files
  # guards: a fetch that reads before the lookup, and an object-id key used for a file git names modified
  # guards: a read that queues on the node's file server

  alias Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Scan do
    @moduledoc false
    def scan(source), do: byte_size(source)
  end

  # One run: lists the files, scans each and returns `{results, paths read}`,
  # the reads counted by the `:file_reader` seam. A trace session of its own
  # (OTP 27) watches the node's file server, which a scan's reads bypass:
  # one server holds every read of a run's parallel rules in a queue.
  defp run(root) do
    read = :ets.new(:read, [:public, :bag])

    Gatehouse.Config.put_scoped(:file_reader, fn path ->
      :ets.insert(read, {Path.basename(path)})
      :file.read_file(path, [:raw])
    end)

    Gatehouse.SourceCache.memoized(fn _memo ->
      server = Process.whereis(:file_server_2)
      session = :trace.session_create(__MODULE__, self(), [])
      :trace.process(session, server, true, [:receive])

      results =
        try do
          for rel <- Gatehouse.SourceRules.listed(root, "**/*.ex") do
            {rel, Gatehouse.SourceCache.fetch(Scan, :size, Path.join(root, rel), &Scan.scan/1)}
          end
        after
          :trace.session_destroy(session)
        end

      Gatehouse.SourceCache.save()
      assert reads(root, []) == []
      {results, read |> :ets.tab2list() |> Enum.map(&elem(&1, 0)) |> Enum.sort()}
    end)
  end

  defp reads(root, read) do
    receive do
      {:trace, _, :receive, {:"$gen_call", _, {:read_file, path}}} ->
        path = IO.chardata_to_string(path)

        if String.starts_with?(path, root <> "/"),
          do: reads(root, [Path.basename(path) | read]),
          else: reads(root, read)

      {:trace, _, _, _} ->
        reads(root, read)
    after
      200 -> read |> Enum.filter(&String.ends_with?(&1, ".ex")) |> Enum.sort()
    end
  end

  @tag scenario: "verification/FR-1308/S1"
  test "verification/FR-1308/S1 a cached run on an unchanged tree reads no tracked file",
       %{tmp_dir: dir} do
    # The node's cache table outlives a run of this test (`--repeat-until-failure`),
    # so the checkout's paths are new to it each run.
    root = Path.join(dir, "repo-#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)
    files = for i <- 1..50, into: %{}, do: {"lib/f#{i}.ex", "defmodule F#{i} do\nend\n"}
    GitFixture.repo!(root, files)

    Gatehouse.Config.put_scoped(:cache_dir, Path.join(dir, "cache"))
    Gatehouse.Config.put_scoped(:root, root)

    {first, reads} = run(root)
    assert length(reads) == 50

    GitFixture.put!(root, "lib/f7.ex", "defmodule F7 do\n  def edited, do: 1\nend\n")
    GitFixture.put!(root, "lib/new.ex", "defmodule New do\nend\n")

    {second, reads} = run(root)
    assert reads == ["f7.ex", "new.ex"]

    fresh = Path.join(dir, "fresh")
    Gatehouse.Config.put_scoped(:cache_dir, fresh)
    {expected, _} = run(root)
    assert second == expected
    assert second != first
  end
end
