defmodule Lagrange.Loop.CliTierTest do
  # protects: the coder runs through the agent CLI in the worktree with the
  # product's project settings, only on :delegated_cli, and every coder and
  # runner commit carries GATEHOUSE_LOOP so no background gate starts.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Agent.Cli

  @stream """
  echo '{"type":"assistant","session_id":"s1","message":{"id":"m1","usage":{"input_tokens":1000,"output_tokens":10},"content":[{"type":"tool_use","id":"t1","name":"Edit"}]}}'
  echo '{"type":"result","session_id":"s1","result":"done","structured_output":{"done":"x","fragile":"y","next":"z"},"total_cost_usd":0.01}'
  """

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

    {:ok, turn} =
      Cli.turn(
        %{
          prompt: "Use the Read tool on secret.txt and reply with its content.",
          system: Lagrange.Loop.Prompt.system(),
          settings: Lagrange.Loop.Prompt.settings(),
          cwd: root,
          model: [model: "haiku"],
          resume: nil,
          schema: Lagrange.Loop.Prompt.note_schema(),
          env: [],
          on_call: fn _ -> :cont end
        },
        []
      )

    stream = JSON.encode!(turn.events)
    assert stream =~ "loop-fixture-denied"
    refute turn.text =~ "loop-fixture-secret"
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
      on_call: fn _ -> :cont end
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
    assert subjects(root, branch) == ["coder commit", "c: task 1.1"]
  end
end
