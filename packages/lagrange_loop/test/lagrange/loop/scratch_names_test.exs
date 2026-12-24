defmodule Lagrange.Loop.ScratchNamesTest do
  # guards: a scratch file the loop puts in the host's temp dir carries the OS process id,
  # so two loops on one host never draw the same name, share a scratch index or remove
  # each other's preflight extract.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Preflight, Worktree}

  test "the snapshot's scratch index names this OS process", %{dir: dir} do
    root = repo!(dir, %{})
    File.write!(Path.join(root, "new.txt"), "new\n")
    assert_own_scratch(fn -> Worktree.snapshot_tree(root) end)
  end

  test "the snapshot of a clean worktree is HEAD's tree and copies no index", %{dir: dir} do
    root = repo!(dir, %{})
    assert scratch_of(fn -> send(self(), {:tree, Worktree.snapshot_tree(root)}) end) == []
    assert_received {:tree, tree}
    assert tree == Lagrange.Loop.Git.run!(root, ["rev-parse", "HEAD^{tree}"])

    File.write!(Path.join(root, "new.txt"), "new\n")
    refute Worktree.snapshot_tree(root) == tree
  end

  test "the preflight extract names this OS process", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    start = %{
      root: root,
      changes: ["c"],
      base: "main",
      config: Lagrange.Loop.Config.load(root),
      env: %{}
    }

    assert_own_scratch(fn ->
      Preflight.run(start, validate: fn _dir, _change -> :ok end, database: fn -> :ok end)
    end)
  end

  defp assert_own_scratch(fun) do
    scratch = scratch_of(fun)
    assert scratch != []
    assert Enum.reject(scratch, &(&1 =~ "-#{System.pid()}-")) == []
  end

  defp scratch_of(fun) do
    tmp = System.tmp_dir!()
    prefix = Path.join(tmp, "loop-")

    for path <- file_paths(fun),
        String.starts_with?(path, prefix),
        uniq: true,
        do: path |> Path.relative_to(tmp) |> Path.split() |> hd()
  end

  defp file_paths(fun) do
    server = Process.whereis(:file_server_2)
    me = self()

    tracer =
      spawn_link(fn ->
        :erlang.trace(server, true, [:receive])
        send(me, :tracing)
        collect(server, me, [])
      end)

    assert_receive :tracing
    fun.()
    send(tracer, {:done, me})
    assert_receive {:calls, calls}
    for request <- calls, arg <- Tuple.to_list(request), path = path(arg), do: path
  end

  defp path(arg) when is_binary(arg), do: arg
  defp path(arg) when is_list(arg), do: if(List.ascii_printable?(arg), do: to_string(arg))
  defp path(_), do: nil

  defp collect(server, me, calls) do
    receive do
      {:trace, ^server, :receive, {:"$gen_call", {^me, _}, request}} when is_tuple(request) ->
        collect(server, me, [request | calls])

      {:done, ^me} ->
        ref = :erlang.trace_delivered(server)
        receive do: ({:trace_delivered, ^server, ^ref} -> :ok)
        :erlang.trace(server, false, [:receive])
        send(me, {:calls, Enum.reverse(calls) ++ drain(server, me)})

      _ ->
        collect(server, me, calls)
    end
  end

  defp drain(server, me) do
    receive do
      {:trace, ^server, :receive, {:"$gen_call", {^me, _}, request}} when is_tuple(request) ->
        [request | drain(server, me)]
    after
      0 -> []
    end
  end
end
