defmodule Lagrange.Loop.SettingsLayerTest do
  # protects: the loop's settings layer keeps the soft-limit hook and gives a
  # Bash call a 10-minute default timeout and a 1-hour ceiling, so a gate the
  # harness backgrounds is not killed at the 2-minute default; under the
  # default `turn_waits` it holds the turn-waits hook and the coder has no
  # Monitor, and `turn_waits: :allow` takes both back.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.Cli
  alias Lagrange.Loop.Prompt

  @tag scenario: "coding-loop/FR-053/S8"
  test "settings carry the Bash timeouts and keep the PostToolUse hook" do
    settings = JSON.decode!(Prompt.settings())

    assert settings["env"] == %{
             "BASH_DEFAULT_TIMEOUT_MS" => "600000",
             "BASH_MAX_TIMEOUT_MS" => "3600000",
             "BASH_MAX_OUTPUT_LENGTH" => "15000",
             "CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS" => "1",
             "CLAUDE_CODE_PROMPT_CACHE_TTL" => "1h"
           }

    assert [%{"hooks" => [%{"command" => command}]}] = settings["hooks"]["PostToolUse"]
    assert command =~ "LAGRANGE_LOOP_SOFT"
  end

  @runner_gates [
    "Bash(mix openspec.check:*)",
    "Bash(mix gatehouse.openspec.ids:*)",
    "Bash(mix gatehouse.openspec.check:*)",
    "Bash(mix precommit:*)",
    "Bash(mix gatehouse.quiet:*)"
  ]

  test "the coder's layer denies the gates the runner runs after the turn, and the brief says so",
       %{dir: dir} do
    for request <- [
          first_request(dir, nil),
          first_request(Path.join(dir, "allow"), "[turn_waits: :allow]")
        ] do
      assert JSON.decode!(request.settings)["permissions"]["deny"] == @runner_gates
      refute request.system =~ "gatehouse.quiet"
    end
  end

  defp first_request(dir, config) do
    opts = if config, do: [config: config], else: []
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, opts)
    {{:ok, :converged, _}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    hd(ScriptedAgent.requests(script))
  end

  test "under the default turn_waits the coder's layer runs the turn-waits hook on Bash and has no Monitor",
       %{dir: dir} do
    request = first_request(dir, nil)
    settings = JSON.decode!(request.settings)

    assert [
             %{"matcher" => "Bash", "hooks" => [%{"command" => command}]},
             %{"matcher" => "Agent|Task"}
           ] =
             settings["hooks"]["PreToolUse"]

    assert command =~ "LAGRANGE_LOOP_TURN_HOOK"
    assert request.tools == "Read,Edit,Write,Bash,Grep,Glob,Skill,Agent,TaskStop"

    assert request.prompt =~
             "\nTools: Read, Edit, Write, Bash, Grep, Glob, Skill, Agent, TaskStop\n"

    # The CLI hands the hook's path to the turn, and the path is the shipped script.
    {_, hook} = List.keyfind(Cli.env_vars(request), "LAGRANGE_LOOP_TURN_HOOK", 0)
    assert File.regular?(hook)
    assert Path.basename(hook) == "turn-waits.sh"
  end

  @tag scenario: "coding-loop/FR-481/S5"
  test "turn_waits: :allow leaves the PreToolUse entry out and gives Monitor back", %{dir: dir} do
    request = first_request(dir, "[turn_waits: :allow]")
    settings = JSON.decode!(request.settings)

    refute Map.has_key?(settings["hooks"], "PreToolUse")
    assert [%{"hooks" => [%{"command" => soft}]}] = settings["hooks"]["PostToolUse"]
    assert soft =~ "LAGRANGE_LOOP_SOFT"
    assert request.tools == "Read,Edit,Write,Bash,Grep,Glob,Skill,Monitor,TaskStop"

    assert request.prompt =~
             "\nTools: Read, Edit, Write, Bash, Grep, Glob, Skill, Monitor, TaskStop\n"
  end

  test "turn_waits takes only :deny or :allow" do
    assert_raise ArgumentError, ~r/turn_waits/, fn ->
      Lagrange.Loop.Config.validate(turn_waits: :maybe)
    end
  end
end
