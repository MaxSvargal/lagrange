defmodule Gatehouse.ExecutableTest do
  # guards: a command found once is not searched for on PATH again, so the event writer's
  # git calls from writers side by side do not queue on the node's one file server.
  use ExUnit.Case, async: true

  alias Gatehouse.Events.Context

  test "a name found once is found again with no file server call" do
    path = Gatehouse.Executable.find("git")
    assert is_binary(path) and Path.type(path) == :absolute
    assert {^path, []} = file_calls(fn -> Gatehouse.Executable.find("git") end)
  end

  test "a name not on PATH is nil, and its command is the bare name" do
    assert Gatehouse.Executable.find("gatehouse-no-such-command") == nil

    assert Gatehouse.Executable.command("gatehouse-no-such-command") ==
             "gatehouse-no-such-command"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "the event context's git call after the first asks the file server at most once",
       %{tmp_dir: dir} do
    Context.git(dir, ["--version"])
    {{:ok, _}, calls} = file_calls(fn -> Context.git(dir, ["--version"]) end)
    assert length(calls) <= 1, "file server calls: #{inspect(calls)}"
  end

  defp file_calls(fun) do
    server = Process.whereis(:file_server_2)
    me = self()

    tracer =
      spawn_link(fn ->
        :erlang.trace(server, true, [:receive])
        send(me, :tracing)
        collect(server, me, [])
      end)

    assert_receive :tracing
    result = fun.()
    send(tracer, {:done, me})
    assert_receive {:calls, calls}
    {result, calls}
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
