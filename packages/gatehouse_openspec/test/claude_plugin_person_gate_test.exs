defmodule Gatehouse.OpenSpec.ClaudePluginPersonGateTest do
  @moduledoc """
  The plugin's `person-gate.sh` runs a person-gated command once on the
  person's answer to a question that names it (`verification/FR-1139`).
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1139

  @package Path.expand("..", __DIR__)
  @hooks Path.join(@package, "priv/claude_plugin/hooks/hooks.json")
  @accept "mix lagrange.loop accept add-x"

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    project = Path.join(dir, "project")
    File.mkdir_p!(Path.join(project, "_build"))
    File.write!(Path.join(project, ".gatehouse.exs"), "[]\n")
    {_, 0} = System.cmd("git", ["init", "-q", "-b", "main", project])

    ctx = %{
      dir: dir,
      project: project,
      transcript: Path.join(dir, "transcript.jsonl"),
      ledger: Path.join(project, ".git/gatehouse/command-runs.tsv")
    }

    gate!(ctx, [~w(mix lagrange.loop accept)])
    transcript!(ctx, [said("Land add-x.")])
    {:ok, ctx}
  end

  defp gate!(ctx, gated, permissions \\ []) do
    File.write!(
      Path.join(ctx.project, "_build/gatehouse_person_gate.json"),
      JSON.encode!(%{person_gated: gated, standing_permissions: permissions})
    )
  end

  defp said(text), do: %{type: "user", message: %{role: "user", content: text}}

  defp answered(id, questions) do
    [
      %{
        type: "assistant",
        message: %{
          id: "m-" <> id,
          role: "assistant",
          content: [
            %{
              type: "tool_use",
              id: id,
              name: "AskUserQuestion",
              input: %{questions: for({question, _} <- questions, do: %{question: question})}
            }
          ]
        }
      },
      %{
        type: "user",
        message: %{
          role: "user",
          content: [%{type: "tool_result", tool_use_id: id, content: "answered"}]
        },
        toolUseResult: %{answers: Map.new(questions)}
      }
    ]
  end

  defp transcript!(ctx, lines),
    do: File.write!(ctx.transcript, Enum.map(List.flatten(lines), &[JSON.encode!(&1), "\n"]))

  defp digest(command),
    do: :crypto.hash(:sha256, command) |> Base.encode16(case: :lower) |> binary_part(0, 12)

  defp question(command), do: "Run `#{command}`? cmd:#{digest(command)}"

  defp yes(command, id \\ "toolu_1"), do: answered(id, [{question(command), "Yes, run it"}])

  # The hook as hooks.json registers it for Bash: its decision and its reason.
  defp hook(ctx, command, extra \\ %{}, env \\ []) do
    input = Path.join(ctx.dir, "input.json")

    File.write!(
      input,
      JSON.encode!(
        Map.merge(
          %{
            tool_name: "Bash",
            tool_input: %{command: command},
            cwd: ctx.project,
            session_id: "s1",
            transcript_path: ctx.transcript
          },
          extra
        )
      )
    )

    [script] =
      for %{"matcher" => "Bash", "hooks" => hooks} <-
            JSON.decode!(File.read!(@hooks))["hooks"]["PreToolUse"],
          %{"command" => command} <- hooks,
          command =~ "person-gate.sh",
          do: command

    {out, 0} =
      System.shell(~s(#{script} < "#{input}"),
        env: [{"CLAUDE_PLUGIN_ROOT", @package}, {"GATEHOUSE_ACTOR", "person"}] ++ env
      )

    case out do
      "" ->
        :none

      json ->
        answer = JSON.decode!(json)["hookSpecificOutput"]
        {answer["permissionDecision"], answer["permissionDecisionReason"]}
    end
  end

  defp rows(ctx) do
    case File.read(ctx.ledger) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&String.split(&1, "\t"))
      {:error, :enoent} -> []
    end
  end

  @tag scenario: "verification/FR-1139/S1"
  test "an answered command is allowed once", ctx do
    transcript!(ctx, [said("Land add-x."), yes(@accept)])

    assert {"allow", _} = hook(ctx, @accept)
    digest = digest(@accept)
    assert [[_, "s1", "toolu_1", ^digest, "answer:toolu_1", "mix lagrange.loop"]] = rows(ctx)
  end

  @tag scenario: "verification/FR-1139/S2"
  test "a replay is refused", ctx do
    transcript!(ctx, [said("Land add-x."), yes(@accept)])
    assert {"allow", _} = hook(ctx, @accept)

    assert {"deny", reason} = hook(ctx, @accept)
    assert reason =~ "spent"
    assert [_] = rows(ctx)
  end

  test "two calls at the same moment share one answer", ctx do
    transcript!(ctx, [said("Land add-x."), yes(@accept)])

    decisions =
      1..4
      |> Task.async_stream(fn n ->
        dir = Path.join(ctx.dir, "call-#{n}")
        File.mkdir_p!(dir)
        elem(hook(%{ctx | dir: dir}, @accept), 0)
      end)
      |> Enum.map(&elem(&1, 1))

    assert Enum.sort(decisions) == ["allow", "deny", "deny", "deny"]
    assert [_] = rows(ctx)
  end

  @tag scenario: "verification/FR-1139/S3"
  test "an edited command is refused with its own digest", ctx do
    transcript!(ctx, [said("Land add-x."), yes(@accept)])

    for edited <- ["mix lagrange.loop accept add-y", @accept <> " ", @accept <> "\n"] do
      assert {"deny", reason} = hook(ctx, edited)
      assert reason =~ "cmd:" <> digest(edited)
    end

    assert rows(ctx) == []
  end

  @tag scenario: "verification/FR-1139/S4"
  test "no answer is refused with the line to ask", ctx do
    assert {"deny", reason} = hook(ctx, @accept)
    assert reason =~ question(@accept)
    assert reason =~ "Yes, run it"
  end

  @tag scenario: "verification/FR-1139/S5"
  test "another label or two digests grant nothing", ctx do
    two = question(@accept) <> " or cmd:" <> digest("mix lagrange.loop accept add-y")

    for {question, label} <- [
          {question(@accept), "No"},
          {question(@accept), "Yes, run it later"},
          {two, "Yes, run it"},
          {"Run it? cmd:" <> digest(@accept), "Yes, run it"}
        ] do
      transcript!(ctx, [said("Land add-x."), answered("toolu_1", [{question, label}])])
      assert {"deny", _} = hook(ctx, @accept)
    end

    assert rows(ctx) == []
  end

  test "one of several questions grants only its own command", ctx do
    other = "mix lagrange.loop accept add-y"

    transcript!(ctx, [
      said("Land them."),
      answered("toolu_1", [{question(@accept), "Yes, run it"}, {question(other), "No"}])
    ])

    assert {"deny", _} = hook(ctx, other)
    assert {"allow", _} = hook(ctx, @accept)
  end

  @tag scenario: "verification/FR-1139/S6"
  test "a newer message ends the answer", ctx do
    for newer <- ["Wait.", [%{type: "text", text: "Wait."}]] do
      transcript!(ctx, [said("Land add-x."), yes(@accept), said(newer)])
      assert {"deny", _} = hook(ctx, @accept)
    end

    assert rows(ctx) == []
  end

  @tag scenario: "verification/FR-1139/S7"
  test "quoting the words is not gating", ctx do
    for command <- [
          ~s(echo "mix lagrange.loop accept add-x"),
          "echo 'a; mix lagrange.loop accept add-x'",
          "grep accept log.txt",
          "git log --oneline",
          "mix lagrange.loop status"
        ],
        do: assert(hook(ctx, command) == :none, command)

    assert rows(ctx) == []
  end

  test "the words are gated at every command position", ctx do
    for command <- [
          "cd x && #{@accept}",
          "true; #{@accept}",
          "false || #{@accept}",
          "yes | #{@accept}",
          "true\n#{@accept}",
          "MIX_ENV=dev A='b c' #{@accept}",
          "mix  'lagrange.loop' accept add-x"
        ],
        do: assert({"deny", _} = hook(ctx, command), command)
  end

  test "the row names the command's words, never an assignment's value", ctx do
    command = "TOKEN=secret " <> @accept
    transcript!(ctx, [said("Land add-x."), yes(command)])

    assert {"allow", _} = hook(ctx, command)
    assert [[_, _, _, _, _, "mix lagrange.loop"]] = rows(ctx)
  end

  test "a project with no settings is not gated", ctx do
    File.rm!(Path.join(ctx.project, ".gatehouse.exs"))
    assert hook(ctx, @accept) == :none
  end
end
