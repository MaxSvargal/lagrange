defmodule Gatehouse.OpenSpec.ClaudePluginPersonGateTest do
  @moduledoc """
  The plugin's `person-gate.sh` runs a person-gated command once on the
  person's answer to a question that names it (`verification/FR-1139`) or
  under a standing permission, for the main session only
  (`verification/FR-1140`).
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1139, verification/FR-1140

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
      export(ctx, gated, permissions)
    )
  end

  defp export(ctx, gated, permissions) do
    source = File.read!(Path.join(ctx.project, ".gatehouse.exs"))
    hash = Base.encode16(:crypto.hash(:sha256, source), case: :lower)
    JSON.encode!(%{hash: hash, person_gated: gated, standing_permissions: permissions})
  end

  # A `mix` that logs its arguments and exports `text`, or fails with none.
  defp stub_mix!(ctx, text) do
    bin = Path.join(ctx.dir, "bin")
    File.mkdir_p!(bin)
    if text, do: File.write!(Path.join(bin, "export.json"), text)

    File.write!(Path.join(bin, "mix"), """
    #!/usr/bin/env bash
    echo "$PWD $*" >> "#{bin}/log"
    cp "#{bin}/export.json" _build/gatehouse_person_gate.json
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    [{"PATH", bin <> ":" <> System.get_env("PATH")}]
  end

  defp exports(ctx),
    do: ctx.dir |> Path.join("bin/log") |> File.read!() |> String.split("\n", trim: true)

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

  test "a changed .gatehouse.exs is exported once and its removed permission is gone", ctx do
    accept = ~w(mix lagrange.loop accept)
    gate!(ctx, [accept], [permission("accept", accept)])
    assert {"allow", _} = hook(ctx, @accept)

    File.write!(Path.join(ctx.project, ".gatehouse.exs"), "[openspec: []]\n")
    path = stub_mix!(ctx, export(ctx, [accept], []))

    for _ <- 1..2, do: assert({"deny", _} = hook(ctx, @accept, %{}, path))
    assert [export] = exports(ctx)
    assert export =~ ~r{/project gatehouse\.openspec\.gate_export$}
    assert [_] = rows(ctx)
  end

  test "a failed export keeps the gate, grants no permission and is not repeated", ctx do
    accept = ~w(mix lagrange.loop accept)
    gate!(ctx, [accept], [permission("accept", accept)])
    File.write!(Path.join(ctx.project, ".gatehouse.exs"), "[openspec: []]\n")
    path = stub_mix!(ctx, nil)

    for _ <- 1..2, do: assert({"deny", _} = hook(ctx, @accept, %{}, path))
    assert [_] = exports(ctx)

    transcript!(ctx, [said("Land add-x."), yes(@accept)])
    assert {"allow", _} = hook(ctx, @accept, %{}, path)
  end

  defp permission(id, words), do: %{id: id, command: words, recorded: "2026-11-07"}

  @tag scenario: "verification/FR-1140/S1"
  test "a subagent is refused even with an answer", ctx do
    transcript!(ctx, [said("Land add-x."), yes(@accept)])

    assert {"deny", reason} = hook(ctx, @accept, %{agent_id: "agent-7"})
    assert reason =~ "subagent agent-7"
    assert rows(ctx) == []
  end

  @tag scenario: "verification/FR-1140/S2"
  test "a loop actor is refused even with an answer or a permission", ctx do
    gate!(ctx, [~w(mix lagrange.loop accept)], [permission("accept", ~w(mix lagrange.loop))])
    transcript!(ctx, [said("Land add-x."), yes(@accept)])

    for actor <- ["agent", "runner"] do
      assert {"deny", reason} = hook(ctx, @accept, %{}, [{"GATEHOUSE_ACTOR", actor}])
      assert reason =~ "GATEHOUSE_ACTOR=" <> actor
    end

    assert rows(ctx) == []
  end

  @tag scenario: "verification/FR-1140/S3"
  test "a standing permission runs with no question and is logged", ctx do
    resume = ~w(mix lagrange.loop resume)
    gate!(ctx, [resume], [permission("resume-held", resume)])

    assert {"allow", _} = hook(ctx, "mix lagrange.loop resume add-x", %{tool_use_id: "toolu_9"})

    assert [[_, "s1", "toolu_9", _, "permission:resume-held", "mix lagrange.loop"]] = rows(ctx)
  end

  @tag scenario: "verification/FR-1140/S4"
  test "a permission does not cover another command", ctx do
    reject = ~w(mix lagrange.loop reject)
    gate!(ctx, [~w(mix lagrange.loop accept), reject], [permission("reject", reject)])

    assert {"deny", reason} = hook(ctx, @accept)
    assert reason =~ question(@accept)
    assert {"deny", _} = hook(ctx, "mix lagrange.loop reject add-x && " <> @accept)
    assert rows(ctx) == []

    assert {"allow", _} = hook(ctx, "mix lagrange.loop reject add-x")
    assert [[_, _, _, _, "permission:reject", _]] = rows(ctx)
  end

  test "a permission leaves the rest of the line to the session's own rules", ctx do
    accept = ~w(mix lagrange.loop accept)
    gate!(ctx, [accept], [permission("accept", accept)])

    assert hook(ctx, @accept <> "; rm -r x") == :none
    assert hook(ctx, "mix lagrange.loop accept $(rm -r x)") == :none
    assert [_, _] = rows(ctx)
  end

  @tag scenario: "verification/FR-1140/S5"
  test "a commit under a grant carries its trailer", ctx do
    commit = ~w(git commit)
    gate!(ctx, [commit])

    for {id, bare} <- [
          {"toolu_1", "git commit -m 'Land it'"},
          {"toolu_2", "git commit -m 'Land it' && echo 'Approved-By: person'"}
        ] do
      transcript!(ctx, [said("Land it."), yes(bare, id)])
      assert {"deny", reason} = hook(ctx, bare)
      assert reason =~ "Approved-By: person"
    end

    assert rows(ctx) == []

    for {id, signed} <- [
          {"toolu_3", "git commit -m 'Land it\n\nApproved-By: person'"},
          {"toolu_4", "git commit -m 'Land it' --trailer 'Approved-By: person'"},
          {"toolu_5", "git commit -m \"$(cat <<'MSG'\nLand it\n\nApproved-By: person\nMSG\n)\""}
        ] do
      transcript!(ctx, [said("Land it."), yes(signed, id)])
      assert {"allow", _} = hook(ctx, signed)
    end

    gate!(ctx, [commit], [permission("commit", commit)])
    transcript!(ctx, [said("Go on.")])
    assert {"deny", reason} = hook(ctx, "git commit -m 'Land it\n\nApproved-By: person'")
    assert reason =~ "Approved-By: orchestrator"
    assert {"allow", _} = hook(ctx, "git commit -m 'Land it\n\nApproved-By: orchestrator'")
    assert [_, _, _, [_, _, _, _, "permission:commit", "git commit"]] = rows(ctx)
  end
end
