defmodule Lagrange.Loop.CommandsTest do
  # protects: coding-loop/FR-437 the usage lines of each `mix lagrange.loop`
  # command name every switch it takes, and coding-loop/FR-009 each MCP tool
  # describes every switch its command takes.
  use ExUnit.Case, async: false, reason: "runs the mix task"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Commands, Mcp}

  defp switches(text) do
    ~r/--([a-z][a-z-]*)/
    |> Regex.scan(text, capture: :all_but_first)
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp taken(name) do
    error =
      assert_raise Mix.Error, fn ->
        Mix.Tasks.Lagrange.Loop.command([name, "--no-such-switch"], [])
      end

    [_, takes] = Regex.run(~r/; #{name} takes (.*)$/, error.message)
    if takes == "no switch", do: [], else: takes |> switches() |> Enum.sort()
  end

  test "each usage block names the switches its command refuses others for" do
    for row <- Commands.listed() ++ Enum.map(["deliver", "after_landing"], &Commands.get/1) do
      named = row.usage |> Enum.map_join(" ", &elem(&1, 0)) |> switches()
      assert {row.name, named} == {row.name, taken(row.name)}
    end
  end

  test "coding-loop/FR-437 help names the usage lines of the command it is asked for" do
    text = capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["help", "resume"]) end)
    assert switches(text) == taken("resume")
    refute text =~ "mix lagrange.loop pause"

    all = capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["help"]) end)
    assert String.trim_trailing(all) == String.trim_trailing(Commands.usage_block())
  end

  test "each MCP tool describes every switch its command takes" do
    assert Mcp.tools() == Enum.map(Commands.tools(), & &1.name)

    assert Enum.sort(Mcp.tools()) ==
             Enum.sort(
               for(r <- Commands.listed(), do: r.name) --
                 ["mcp", "setup", "doctor", "migrate", "help"]
             )

    for tool <- Mcp.handle(~s({"jsonrpc":"2.0","id":1,"method":"tools/list"}))["result"]["tools"] do
      described = switches(tool["description"])

      for switch <- taken(tool["name"]) do
        assert {tool["name"], switch, switch in described} == {tool["name"], switch, true}
      end
    end
  end
end
