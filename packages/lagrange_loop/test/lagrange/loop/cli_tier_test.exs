defmodule Lagrange.Loop.CliTierTest do
  # protects: the coder runs through the agent CLI in the worktree with the
  # product's project settings, only on :delegated_cli, and every coder and
  # runner commit carries GATEHOUSE_LOOP so no background gate starts.
  # guards: a CLI that is not signed in fails loud with the sign-in hint in
  # the tier tests, in record.sh and in the loop (a harness fault, exit 20),
  # and record.sh keeps no local path or account detail in a stream.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.Cli

  @stream """
  echo '{"type":"assistant","session_id":"s1","message":{"id":"m1","usage":{"input_tokens":1000,"output_tokens":10},"content":[{"type":"tool_use","id":"t1","name":"Edit"}]}}'
  echo '{"type":"result","session_id":"s1","result":"done","structured_output":{"done":"x","fragile":"y","next":"z"},"total_cost_usd":0.01}'
  """

  @unsigned """
  echo '{"type":"assistant","error":"authentication_failed","message":{"id":"m1","usage":{"input_tokens":0,"output_tokens":0},"content":[{"type":"text","text":"Not logged in · Please run /login"}]}}'
  echo '{"type":"result","subtype":"success","is_error":true,"result":"Not logged in · Please run /login","session_id":"s1"}'
  exit 1
  """

  @hint "agent CLI not signed in: export CLAUDE_CODE_OAUTH_TOKEN (claude setup-token)"

  defp request(cwd),
    do: %{
      prompt: "p",
      system: Lagrange.Loop.Prompt.system(),
      settings: Lagrange.Loop.Prompt.settings(),
      cwd: cwd,
      model: [model: "haiku"],
      resume: nil,
      schema: Lagrange.Loop.Prompt.note_schema(),
      env: [],
      on_call: fn _, _ -> :cont end
    }

  defp executable!(path, body) do
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
    path
  end

  @tag :integration_cli
  @tag scenario: "coding-loop/FR-007/S1"
  test "a hook of the product's settings denies a read as in an attended session", %{dir: dir} do
    settings =
      ~s({"hooks":{"PreToolUse":[{"matcher":"Read","hooks":[{"type":"command","command":"echo '{\\"hookSpecificOutput\\":{\\"hookEventName\\":\\"PreToolUse\\",\\"permissionDecision\\":\\"deny\\",\\"permissionDecisionReason\\":\\"loop-fixture-denied\\"}}'"}]}]}})

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        files: %{".claude/settings.json" => settings, "secret.txt" => "loop-fixture-secret"}
      )

    turn =
      cli_turn!(%{
        request(root)
        | prompt: "Use the Read tool on secret.txt and reply with its content."
      })

    stream = JSON.encode!(turn.events)
    assert stream =~ "loop-fixture-denied"
    refute turn.text =~ "loop-fixture-secret"
  end

  @tag scenario: "coding-loop/FR-250/S1"
  test "a CLI not on PATH is a harness fault naming it, not an agent exit", %{dir: dir} do
    assert {:error, reason} = Cli.turn(request(dir), executable: "lagrange-loop-no-such-cli")
    assert reason == Cli.missing("lagrange-loop-no-such-cli")
    assert reason =~ "lagrange-loop-no-such-cli"

    assert {:error, ^reason} =
             Cli.turn(Map.put(request(dir), :as, "nobody"),
               executable: "claude",
               sudo: "lagrange-loop-no-such-cli"
             )
  end

  test "a CLI tier test flunks with the sign-in hint when the CLI is not signed in", %{dir: dir} do
    cli = executable!(Path.join(dir, "claude"), "cat > /dev/null\n" <> @unsigned)

    error =
      assert_raise ExUnit.AssertionError, fn -> cli_turn!(request(dir), executable: cli) end

    assert error.message == @hint
  end

  test "a loop whose CLI is not signed in ends failed naming the sign-in", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    cli = executable!(Path.join(dir, "claude"), "cat > /dev/null\n" <> @unsigned)

    {{:ok, :failed, loop}, _} =
      run_loop(root, ["c"], [], agent: Cli, agent_opts: [executable: cli])

    assert Lagrange.Loop.Runner.exit_code(:failed) == 20
    assert [%{ask: "harness fault: " <> @hint}] = runs(loop)
    assert [%{data: %{"reason" => @hint}}] = events(loop, "harness_fault")
  end

  test "record.sh stops on a stream that is not signed in and keeps no partial file",
       %{dir: dir} do
    bin = Path.join(dir, "bin")
    out = Path.join(dir, "streams")
    File.mkdir_p!(bin)

    executable!(Path.join(bin, "claude"), """
    [ "$1" = "--version" ] && { echo "0.0.0 (fake)"; exit 0; }
    #{@unsigned}
    """)

    script = Path.expand("test/fixtures/loop/record.sh")

    {text, status} =
      System.cmd("sh", [script, "opus"],
        env: [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"LOOP_STREAMS", out}],
        stderr_to_stdout: true
      )

    assert status == 1
    assert text =~ @hint
    refute File.exists?(Path.join(out, "usage_peak.jsonl"))
  end

  test "record.sh keeps no local path, account detail or rate limit in a stream", %{dir: dir} do
    bin = Path.join(dir, "bin")
    out = Path.join(dir, "streams")
    File.mkdir_p!(bin)

    executable!(Path.join(bin, "claude"), ~S"""
    [ "$1" = "--version" ] && { echo "0.0.0 (fake)"; exit 0; }
    echo '{"type":"system","subtype":"init","cwd":"/private'"$PWD"'","session_id":"s1","claude_code_version":"0.0.0","memory_paths":["'"$HOME"'/.claude/projects/x"],"mcp_servers":[{"name":"account mail"}]}'
    echo '{"type":"rate_limit_event","rate_limit_info":{"utilization":0.4}}'
    echo '{"type":"assistant","session_id":"s1","message":{"id":"m1","usage":{"input_tokens":1,"output_tokens":1},"content":[{"type":"tool_use","id":"t1","name":"Read","input":{"file_path":"'"$PWD"'/small.txt"}}]}}'
    echo '{"type":"result","is_error":false,"result":"done","session_id":"s1"}'
    """)

    {_text, 0} =
      System.cmd("sh", [Path.expand("test/fixtures/loop/record.sh"), "opus"],
        env: [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"LOOP_STREAMS", out}],
        stderr_to_stdout: true
      )

    stream = File.read!(Path.join(out, "usage_peak.jsonl"))
    assert stream =~ ~s("cwd":"/fixture")
    assert stream =~ ~s("file_path":"/fixture/small.txt")
    assert stream =~ ~s("claude_code_version":"0.0.0")
    refute stream =~ System.user_home!()
    refute stream =~ "account mail"
    refute stream =~ "rate_limit"
  end

  @tag scenario: "coding-loop/FR-259/S1"
  test "a turn's argv carries --strict-mcp-config" do
    request = %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: "/w",
      model: [model: "opus", effort: "high"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

    for req <- [request, %{request | resume: "id"}] do
      args = Cli.args(req, "id")
      assert "--strict-mcp-config" in args
      refute "--mcp-config" in args
    end
  end

  test "the CLI runs in the worktree on the product's project settings only" do
    request = %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: "/w",
      model: [model: "opus", effort: "high"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

    args = Cli.args(request, "id")

    assert ["--setting-sources", "project"] ==
             Enum.drop_while(args, &(&1 != "--setting-sources")) |> Enum.take(2)

    assert "--session-id" in args
    refute "--resume" in args
    assert "--resume" in Cli.args(%{request | resume: "id"}, "id")
  end

  @tag scenario: "coding-loop/FR-007/S2"
  test "an :api tier refuses the start naming the setting", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[tier: :api]")
    {{:refused, [reason]}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    assert reason =~ "loop: [tier: :api]"
    assert reason =~ ":delegated_cli"
    assert ScriptedAgent.requests(script) == []
  end

  @tag scenario: "coding-loop/FR-007/S3"
  test "neither the coder's nor the runner's commit starts the background gate", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    log = Path.join(dir, "hooks.log")
    hooks = Path.join(dir, "hooks")
    File.mkdir_p!(hooks)

    executable!(
      Path.join(hooks, "pre-commit"),
      ~s(echo "readonly loop=$GATEHOUSE_LOOP actor=$GATEHOUSE_ACTOR" >> "#{log}"\n)
    )

    executable!(
      Path.join(hooks, "post-commit"),
      ~s([ -n "$GATEHOUSE_LOOP" ] || echo "background gate started" >> "#{log}"\n)
    )

    git!(root, ["config", "core.hooksPath", hooks])

    cli =
      executable!(Path.join(dir, "fake-claude"), """
      cat > /dev/null
      echo "coder loop=$GATEHOUSE_LOOP actor=$GATEHOUSE_ACTOR" >> "#{log}"
      echo coder > lib/coder.ex
      git add -A && git commit -q -m "coder commit"
      #{@stream}
      """)

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [], agent: Cli, agent_opts: [executable: cli])

    lines = log |> File.read!() |> String.split("\n", trim: true)
    assert "coder loop=1 actor=agent" in lines
    assert Enum.count(lines, &(&1 == "readonly loop=1 actor=agent")) >= 1
    assert Enum.count(lines, &String.starts_with?(&1, "readonly loop=1")) == 2
    refute "background gate started" in lines
    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    assert subjects(root, branch) == ["coder commit", "C 1.1"]
  end
end
