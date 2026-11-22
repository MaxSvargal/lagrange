defmodule Ops.OrchestratorStubTest do
  @moduledoc "The stub `lagrange-loop` server of the orchestrator skill's live tier (`coding-loop/FR-122`)."
  use ExUnit.Case, async: true

  @stub Path.expand("support/orchestrator_live/stub_loop_server.exs", __DIR__)

  @moduletag :tmp_dir
  @tag subject: "coding-loop/FR-122"
  test "lists the tools, answers from the fixture and records each call with its arguments",
       %{tmp_dir: dir} do
    fixture = Path.join(dir, "fixture.json")
    calls = Path.join(dir, "calls.jsonl")

    File.write!(
      fixture,
      JSON.encode!(%{
        "tools" => [["inbox", ""], ["answer", ""]],
        "answers" => [
          %{"tool" => "inbox", "match" => "--for orchestrator", "text" => "item-9 park\n"}
        ]
      })
    )

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        {:line, 65_536},
        args: [@stub, fixture, calls]
      ])

    ask = fn id, method, params ->
      Port.command(
        port,
        JSON.encode!(%{"jsonrpc" => "2.0", "id" => id, "method" => method, "params" => params}) <>
          "\n"
      )

      assert_receive {^port, {:data, {:eol, line}}}, 10_000
      JSON.decode!(line)["result"]
    end

    assert %{"serverInfo" => %{"name" => "lagrange-loop"}} = ask.(1, "initialize", %{})
    assert %{"tools" => tools} = ask.(2, "tools/list", %{})
    assert Enum.map(tools, & &1["name"]) == ["inbox", "answer"]

    assert %{"content" => [%{"text" => "item-9 park\n"}]} =
             ask.(3, "tools/call", %{
               "name" => "inbox",
               "arguments" => %{"args" => ["--for", "orchestrator"]}
             })

    ask.(4, "tools/call", %{
      "name" => "answer",
      "arguments" => %{"args" => ["item-9", "retry", "--by", "orchestrator"]}
    })

    Port.close(port)

    assert [_, %{"tool" => "answer", "args" => ["item-9", "retry", "--by", "orchestrator"]}] =
             for(
               line <- String.split(File.read!(calls), "\n", trim: true),
               do: JSON.decode!(line)
             )
  end
end
