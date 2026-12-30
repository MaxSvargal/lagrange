defmodule Lagrange.Loop.McpServerTest do
  # protects: coding-loop/FR-009 a person's chat drives the loop through
  # `mix lagrange.loop mcp`, its tools are the commands, the orchestrator's
  # acts name their actor, a live server is an orchestrator present, and a
  # coder's session lists none of the loop's tools.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Mcp, Orchestrator}
  alias Lagrange.Loop.Agent.Cli

  @scr "openspec/changes/c/scr/001-why.md"
  @mcp_json ~s({"mcpServers":{"lagrange-loop":{"command":"mix","args":["lagrange.loop","mcp"]}}})

  setup do
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => "ann", "LAGRANGE_SESSION_ID" => nil})
    :ok
  end

  # A server over messages: each request line is sent to it, each answer
  # comes back as `{:mcp_out, line}`; `:kill` ends it as a dropped SSH
  # connection does, with no chance to clean up.
  defp connect!(opts \\ []) do
    test = self()

    {:ok, pid} =
      Task.start(fn ->
        Mcp.serve(
          [
            read: fn ->
              receive do
                {:mcp_in, line} -> line
                :mcp_eof -> :eof
              end
            end,
            write: fn data -> send(test, {:mcp_out, IO.iodata_to_binary(data)}) end
          ] ++ opts
        )
      end)

    assert %{"result" => %{"serverInfo" => _}} = rpc(pid, "initialize", %{})
    pid
  end

  defp rpc(server, method, params) do
    id = System.unique_integer([:positive])

    send(
      server,
      {:mcp_in, JSON.encode!(%{jsonrpc: "2.0", id: id, method: method, params: params}) <> "\n"}
    )

    assert_receive {:mcp_out, line}, 120_000
    assert %{"id" => ^id} = answer = JSON.decode!(line)
    answer
  end

  defp call(server, tool, args) do
    %{"result" => result} = rpc(server, "tools/call", %{name: tool, arguments: %{args: args}})
    result
  end

  # The input ends, as when the chat closes its end of the pipe.
  defp close!(server) do
    ref = Process.monitor(server)
    send(server, :mcp_eof)
    assert_receive {:DOWN, ^ref, :process, ^server, :normal}
  end

  defp text(%{"content" => content}), do: Enum.map_join(content, "", & &1["text"])

  defp loop!(args), do: capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end)

  defp in_root(root, fun) do
    File.cd!(root, fun)
  end

  @tag scenario: "coding-loop/FR-009/S1"
  test "a chat answers an ask", %{dir: dir} do
    test = self()
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`", "2.2 Edit `lib/b.ex`"])}})
    seen = fn req -> send(test, {:turn, req.prompt, req.resume}) end

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}},
        %{write: %{"lib/b.ex" => "wip", @scr => "evidence"}},
        %{run: seen, write: %{"lib/b.ex" => "b"}}
      ])

    run = Enum.find(runs(loop), &(&1.state == :waiting))
    assert run.session_id

    runner = [
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ -> check(d) end,
      prepare: false
    ]

    in_root(root, fn ->
      server = connect!(runner: runner)
      result = call(server, "answer", [String.slice(run.id, 0, 8), "use the sku"])

      refute result["isError"]
      assert text(result) =~ "run #{String.slice(run.id, 0, 8)}: answer recorded"
      close!(server)

      delivered =
        capture_io(fn ->
          Mix.Tasks.Lagrange.Loop.command(["deliver", String.slice(run.id, 0, 8)], runner: runner)
        end)

      assert delivered =~ "run #{String.slice(run.id, 0, 8)}: converged"
    end)

    assert_received {:turn, prompt, resume}
    assert prompt =~ "use the sku"
    assert resume == run.session_id
    assert Enum.find(runs(loop), &(&1.id == run.id)).state == :converged
    assert [act] = Orchestrator.acts(root, "ann")
    assert act =~ "ann mcp: answer #{String.slice(run.id, 0, 8)} use the sku"
    assert act =~ "actor person"
  end

  @tag scenario: "coding-loop/FR-009/S2"
  test "a coder cannot answer its own ask", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, files: %{".mcp.json" => @mcp_json})

    {{:ok, :converged, _}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    [first | _] = ScriptedAgent.requests(script)
    args = Cli.args(first, "id")

    assert File.read!(Path.join(first.cwd, ".mcp.json")) == @mcp_json
    assert listed_tools(first.cwd, args) -- loop_tools() == listed_tools(first.cwd, args)
    refute Enum.any?(args, &String.contains?(&1, "mcp__lagrange-loop__"))

    # The rule the check models: without --strict-mcp-config the session
    # would read the worktree's .mcp.json and list every loop tool.
    lax = List.delete(args, "--strict-mcp-config")
    assert "mcp__lagrange-loop__answer" in listed_tools(first.cwd, lax)
  end

  # The MCP tools an agent CLI session started with `args` in `cwd` lists:
  # the project's `.mcp.json` unless `--strict-mcp-config`, and each
  # `--mcp-config` file or JSON; a server running `mix lagrange.loop mcp`
  # lists the loop's tools.
  defp listed_tools(cwd, args) do
    project =
      if "--strict-mcp-config" in args,
        do: [],
        else: [File.read!(Path.join(cwd, ".mcp.json"))]

    configs =
      args
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.flat_map(fn
        ["--mcp-config", value] -> [if(File.exists?(value), do: File.read!(value), else: value)]
        _ -> []
      end)

    for source <- project ++ configs,
        {name, server} <- JSON.decode!(source)["mcpServers"],
        server["args"] == ["lagrange.loop", "mcp"],
        tool <- Mcp.tools(),
        do: "mcp__#{name}__#{tool}"
  end

  defp loop_tools, do: Enum.map(Mcp.tools(), &"mcp__lagrange-loop__#{&1}")

  @tag scenario: "coding-loop/FR-009/S3"
  test "the orchestrator's presence and acts", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    in_root(root, fn ->
      assert loop!(["status"]) =~ "orchestrator: none"
      server = connect!()
      assert loop!(["status"]) =~ "orchestrator: present (ann)"

      result =
        call(server, "pause", [
          "--by",
          "orchestrator",
          "--reason",
          "staging is red",
          "--lift",
          "staging is green"
        ])

      refute result["isError"]
      assert text(result) =~ "every start is held"

      before = loop!(["status"])
      assert before =~ "orchestrator: present (ann)"
      assert before =~ "by orchestrator"

      ref = Process.monitor(server)
      Process.exit(server, :kill)
      assert_receive {:DOWN, ^ref, :process, ^server, :killed}

      assert Mcp.present(root) == []
      assert loop!(["status"]) =~ "orchestrator: none"
      assert loop!(["log", "--person", "ann"]) =~ "ann mcp: pause, actor orchestrator"
    end)
  end

  test "a closed connection removes its row", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    in_root(root, fn ->
      server = connect!()
      assert [%{person: "ann"}] = Mcp.present(root)
      close!(server)
      assert Ash.read!(Lagrange.Loop.Store.Presence) == []
    end)
  end

  test "the tools are the commands but mcp, setup and migrate, and list over the protocol", %{
    dir: dir
  } do
    {:docs_v1, _, _, _, %{"en" => doc}, _, _} = Code.fetch_docs(Mix.Tasks.Lagrange.Loop)

    commands =
      ~r/^\s+mix lagrange\.loop (\w+)/m
      |> Regex.scan(doc, capture: :all_but_first)
      |> List.flatten()
      |> Enum.uniq()

    assert "mcp" in commands

    assert Enum.sort(Mcp.tools()) ==
             Enum.sort(commands -- ["help", "mcp", "setup", "migrate", "doctor"])

    root = repo!(dir, %{"c" => planned()})

    in_root(root, fn ->
      server = connect!()
      %{"result" => %{"tools" => listed}} = rpc(server, "tools/list", %{})
      assert Enum.map(listed, & &1["name"]) == Mcp.tools()
      assert Enum.all?(listed, &(&1["inputSchema"]["type"] == "object"))

      failed = call(server, "answer", ["nope", "x"])
      assert failed["isError"]
      assert %{"error" => %{"code" => -32_601}} = rpc(server, "no/such", %{})
      close!(server)
    end)
  end
end
