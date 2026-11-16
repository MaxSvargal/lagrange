defmodule Lagrange.Loop.GitResolveTest do
  # guards: a git command the loop runs does not search PATH for git again, so loops and
  # tests that run side by side do not queue on the node's one file server.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Git

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a git command after the first asks the file server at most once", %{tmp_dir: dir} do
    {:ok, _} = Git.run(dir, ["--version"])
    server = Process.whereis(:file_server_2)
    me = self()

    tracer =
      spawn_link(fn ->
        :erlang.trace(server, true, [:receive])
        send(me, :tracing)
        collect(server, me, [])
      end)

    assert_receive :tracing
    {:ok, _} = Git.run(dir, ["--version"])
    send(tracer, {:done, me})
    assert_receive {:calls, calls}
    assert length(calls) <= 1, "file server calls: #{inspect(calls)}"
  end

  defp collect(server, me, calls) do
    receive do
      {:trace, ^server, :receive, {:"$gen_call", {^me, _}, request}} ->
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
      {:trace, ^server, :receive, {:"$gen_call", {^me, _}, request}} ->
        [request | drain(server, me)]
    after
      0 -> []
    end
  end
end
