defmodule Lagrange.Loop.ScoutTest do
  # protects: coding-loop/FR-2160 a coder may start the scout, a read-only
  # subagent on a cheap model, and no other agent type.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.Cli

  @hook Path.expand("../../../priv/hooks/turn-waits.sh", __DIR__)

  defp coder_request(dir, config) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: config)
    {{:ok, :converged, _loop}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    [request] = ScriptedAgent.requests(script)
    request
  end

  defp flag(args, name), do: args |> Enum.drop_while(&(&1 != name)) |> Enum.at(1)

  defp subagent_model(request) do
    case List.keyfind(Cli.env_vars(request), "CLAUDE_CODE_SUBAGENT_MODEL", 0) do
      {_, model} -> model
      nil -> nil
    end
  end

  defp hook(dir, input) do
    file = Path.join(dir, "hook-input.json")
    File.write!(file, JSON.encode!(input))
    System.cmd("bash", ["-c", ~s(bash "#{@hook}" < "#{file}")], stderr_to_stdout: true)
  end

  defp agent_call(type),
    do: %{"tool_name" => "Agent", "tool_input" => %{"subagent_type" => type, "prompt" => "look"}}

  @tag scenario: "coding-loop/FR-2160/S1"
  test "the coder's argv and environment", %{dir: dir} do
    request = coder_request(dir, "[]")
    args = Cli.args(request, "s1")

    assert "Agent" in String.split(flag(args, "--tools"), ",")

    assert %{
             "scout" => %{
               "tools" => ["Read", "Grep", "Glob"],
               "model" => "haiku",
               "prompt" => prompt
             }
           } =
             JSON.decode!(flag(args, "--agents"))

    assert prompt =~ "eight files" and prompt =~ "300 words"
    assert subagent_model(request) == "haiku"
    assert request.system =~ "`scout`"

    settings = JSON.decode!(request.settings)
    assert Enum.any?(settings["hooks"]["PreToolUse"], &(&1["matcher"] =~ "Agent"))
  end

  @tag scenario: "coding-loop/FR-2160/S1"
  test "a reviewer turn holds none of it", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    verdict = %{
      text: ~s({"verdict":"pass","findings":[]}),
      note: %{"verdict" => "pass", "findings" => []}
    }

    review = ScriptedAgent.start([verdict])

    {{:ok, :converged, _loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], review: review)

    [request | _] = ScriptedAgent.requests(review)
    args = Cli.args(request, "s1")

    refute "--agents" in args
    refute "Agent" in String.split(flag(args, "--tools"), ",")
    assert subagent_model(request) == nil
    pre = JSON.decode!(request.settings)["hooks"]["PreToolUse"] || []
    refute Enum.any?(pre, &(&1["matcher"] =~ "Agent"))
  end

  @tag scenario: "coding-loop/FR-2160/S2"
  test "a product's scout model", %{dir: dir} do
    request =
      coder_request(dir, ~s([models: [coder: "opus", fallback: "sonnet", scout: "sonnet"]]))

    assert %{"scout" => %{"model" => "sonnet"}} =
             request |> Cli.args("s1") |> flag("--agents") |> JSON.decode!()

    assert subagent_model(request) == "sonnet"
  end

  test "scout: nil drops the scout from the turn", %{dir: dir} do
    request = coder_request(dir, ~s([models: [coder: "opus", fallback: "sonnet", scout: nil]]))
    args = Cli.args(request, "s1")

    refute "--agents" in args
    refute "Agent" in String.split(flag(args, "--tools"), ",")
    assert subagent_model(request) == nil
    refute request.system =~ "`scout`"
  end

  test "a scout model that is not a name is refused" do
    assert_raise ArgumentError, ~r/scout/, fn ->
      Lagrange.Loop.Config.validate(models: [coder: "opus", fallback: "sonnet", scout: 7])
    end
  end

  @tag scenario: "coding-loop/FR-2160/S3"
  test "an agent other than the scout is denied", %{dir: dir} do
    File.mkdir_p!(Path.join(dir, ".claude/agents"))

    File.write!(
      Path.join(dir, ".claude/agents/writer.md"),
      "---\nname: writer\ntools: Edit\n---\nwrite\n"
    )

    assert {out, 2} = hook(dir, agent_call("writer"))
    assert out =~ "scout"
    assert {out, 2} = hook(dir, agent_call("general-purpose"))
    assert out =~ "scout"
    assert {"", 0} = hook(dir, agent_call("scout"))
  end
end
