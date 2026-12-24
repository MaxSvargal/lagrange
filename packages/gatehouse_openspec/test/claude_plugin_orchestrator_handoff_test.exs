defmodule Gatehouse.OpenSpec.ClaudePluginOrchestratorHandoffTest do
  @moduledoc """
  The hand-off hook speaks only to a session that ran `brief
  --orchestrator`, once per trigger, and never stops a tool call
  (`coding-loop/FR-198`).
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-198 the hook raises the compaction and context
  # triggers once per session that is an orchestrator client.

  @script Path.expand("../priv/claude_plugin/scripts/orchestrator-handoff.sh", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    project = Path.join(dir, "project")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q", project])
    common = Path.join([project, ".git", "gatehouse"])
    File.mkdir_p!(common)

    File.write!(
      Path.join(common, "orchestrator-handoff.json"),
      JSON.encode!(%{on_compaction: true, context_tokens: 250_000, landings: 5})
    )

    File.write!(Path.join(common, "orchestrator-client-client"), "2026-11-07T10:00:00Z\n")
    {:ok, project: project, dir: dir}
  end

  defp transcript!(dir, name, lines) do
    path = Path.join(dir, name)
    File.write!(path, Enum.map_join(lines, "", &(JSON.encode!(&1) <> "\n")))
    path
  end

  defp assistant(usage) do
    message = if usage, do: %{role: "assistant", usage: usage}, else: %{role: "assistant"}
    %{type: "assistant", message: message}
  end

  defp hook(input) do
    System.cmd("bash", ["-c", ~s(printf '%s' "$1" | "$0"), @script, JSON.encode!(input)],
      stderr_to_stdout: true
    )
  end

  defp context(out) do
    out = String.trim(out)
    refute out =~ "permissionDecision"
    if out == "", do: nil, else: JSON.decode!(out)["hookSpecificOutput"]["additionalContext"]
  end

  defp used(ctx, session, transcript) do
    %{
      hook_event_name: "PostToolUse",
      session_id: session,
      transcript_path: transcript,
      cwd: ctx.project,
      tool_name: "Bash",
      tool_input: %{command: "ls"}
    }
  end

  @tag scenario: "coding-loop/FR-198/S7"
  test "the hook speaks to a client session, once", %{dir: dir} = ctx do
    transcript =
      transcript!(dir, "t.jsonl", [
        %{type: "user", message: %{role: "user", content: "go"}},
        assistant(%{
          input_tokens: 1000,
          cache_read_input_tokens: 290_000,
          cache_creation_input_tokens: 9000
        }),
        %{type: "user", message: %{role: "user", content: [%{type: "tool_result"}]}}
      ])

    assert {first, 0} = hook(used(ctx, "client", transcript))
    text = context(first)
    assert text =~ "300000 tokens of 250000"
    assert text =~ "mix lagrange.loop handoff --reason context"

    assert {second, 0} = hook(used(ctx, "client", transcript))
    assert context(second) == nil

    assert {other, 0} = hook(used(ctx, "other", transcript))
    assert context(other) == nil

    # A client below the setting hears nothing.
    small = transcript!(dir, "small.jsonl", [assistant(%{input_tokens: 10})])
    File.write!(Path.join(ctx.project, ".git/gatehouse/orchestrator-client-low"), "x\n")
    assert {"", 0} = hook(used(ctx, "low", small))
  end

  @tag scenario: "coding-loop/FR-198/S8"
  test "a source of compact raises the compaction trigger", ctx do
    input = %{
      hook_event_name: "SessionStart",
      source: "compact",
      session_id: "client",
      cwd: ctx.project
    }

    assert {out, 0} = hook(input)
    text = context(out)
    assert text =~ "mix lagrange.loop handoff --reason compaction"
    assert text =~ "mix lagrange.loop brief --orchestrator"
    assert {again, 0} = hook(input)
    refute to_string(context(again)) =~ "handoff"

    # session-start.sh, the plugin's one SessionStart entry, relays it.
    File.rm!(Path.join(ctx.project, ".git/gatehouse/orchestrator-client-client.compaction"))
    File.write!(Path.join(ctx.project, ".gatehouse.exs"), "[]\n")
    bin = Path.join(ctx.dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), "#!/usr/bin/env bash\nexit 0\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)
    start = Path.expand("../priv/claude_plugin/scripts/session-start.sh", __DIR__)

    assert {relayed, 0} =
             System.cmd("bash", ["-c", ~s(printf '%s' "$1" | "$0"), start, JSON.encode!(input)],
               env: [
                 {"PATH", bin <> ":" <> System.get_env("PATH")},
                 {"CLAUDE_PROJECT_DIR", nil},
                 {"CLAUDE_ENV_FILE", nil}
               ]
             )

    assert context(relayed) =~ "mix lagrange.loop handoff --reason compaction"

    assert {start, 0} = hook(%{input | source: "startup", session_id: "client"})
    assert context(start) == nil
    assert {other, 0} = hook(%{input | session_id: "other"})
    assert context(other) == nil
  end

  @tag scenario: "coding-loop/FR-198/S9"
  test "a transcript the hook cannot read changes nothing", %{dir: dir} = ctx do
    missing = Path.join(dir, "missing.jsonl")
    bare = transcript!(dir, "bare.jsonl", [assistant(nil)])
    broken = Path.join(dir, "broken.jsonl")
    File.write!(broken, "not json\n")

    for transcript <- [missing, bare, broken, nil] do
      assert {"", 0} = hook(used(ctx, "client", transcript))
    end

    assert {"", 0} = System.cmd("bash", ["-c", ~s(printf 'not json' | "$0"), @script])
  end

  @tag scenario: "coding-loop/FR-198/S10"
  test "the default settings raise no trigger", %{dir: dir} = ctx do
    File.write!(
      Path.join(ctx.project, ".git/gatehouse/orchestrator-handoff.json"),
      JSON.encode!(%{on_compaction: false, context_tokens: nil, landings: nil})
    )

    transcript = transcript!(dir, "big.jsonl", [assistant(%{input_tokens: 300_000})])

    assert {"", 0} = hook(used(ctx, "client", transcript))
    assert {"", 0} = hook(used(ctx, "client", transcript))

    assert {out, 0} =
             hook(%{
               hook_event_name: "SessionStart",
               source: "compact",
               session_id: "client",
               cwd: ctx.project
             })

    refute to_string(context(out)) =~ "handoff"
  end

  @tag scenario: "coding-loop/FR-753/S3"
  test "the hook speaks once per window", %{dir: dir} = ctx do
    common = Path.join(ctx.project, ".git/gatehouse")

    File.write!(
      Path.join(common, "orchestrator-handoff.json"),
      JSON.encode!(%{
        on_compaction: false,
        context_tokens: nil,
        landings: nil,
        window_tokens: 200_000
      })
    )

    window = Path.join(common, "orchestrator-client-client.window")
    File.write!(window, "1 30000\n")

    at = fn tokens ->
      transcript!(dir, "w#{tokens}.jsonl", [assistant(%{input_tokens: tokens})])
    end

    assert {"", 0} = hook(used(ctx, "client", at.(229_999)))
    assert {first, 0} = hook(used(ctx, "client", at.(230_000)))
    text = context(first)
    assert text =~ "Window 1 is due: the context grew 200000 tokens of 200000"
    assert text =~ "mix lagrange.loop window close"
    refute text =~ "handoff"
    assert {"", 0} = hook(used(ctx, "client", at.(240_000)))
    assert {"", 0} = hook(used(ctx, "other", at.(240_000)))

    # The next window opens at 230000; the hook speaks again past its size.
    File.write!(window, "2 230000\n")
    assert {"", 0} = hook(used(ctx, "client", at.(300_000)))
    assert context(elem(hook(used(ctx, "client", at.(430_000))), 0)) =~ "Window 2 is due"
    assert {"", 0} = hook(used(ctx, "client", at.(500_000)))

    # A compaction ends the open window once.
    File.write!(window, "3 20000\n")

    compact = %{
      hook_event_name: "SessionStart",
      source: "compact",
      session_id: "client",
      cwd: ctx.project
    }

    assert context(elem(hook(compact), 0)) =~ "Window 3 ended with a compaction"
    refute to_string(context(elem(hook(compact), 0))) =~ "Window 3"
  end

  @tag scenario: "coding-loop/FR-198/S7"
  test "session start exports the session id the brief names its client by", %{dir: dir} do
    env_file = Path.join(dir, "env")
    script = Path.expand("../priv/claude_plugin/scripts/session-start.sh", __DIR__)
    input = JSON.encode!(%{session_id: "client", cwd: "/", source: "startup"})

    assert {_, 0} =
             System.cmd("bash", ["-c", ~s(printf '%s' "$1" | "$0"), script, input],
               env: [{"CLAUDE_ENV_FILE", env_file}, {"CLAUDE_PROJECT_DIR", nil}]
             )

    # The file also carries the scheduler flags of `testing/FR-1351`.
    lines = env_file |> File.read!() |> String.split("\n", trim: true)

    assert Enum.filter(lines, &String.contains?(&1, "LAGRANGE_SESSION_ID")) == [
             "export LAGRANGE_SESSION_ID=client"
           ]
  end

  describe "a client registered on its own side" do
    setup ctx do
      File.rm!(Path.join(ctx.project, ".git/gatehouse/orchestrator-handoff.json"))
      :ok
    end

    defp client?(ctx, session),
      do: File.exists?(Path.join(ctx.project, ".git/gatehouse/orchestrator-client-" <> session))

    defp skill(ctx, session, name) do
      %{
        hook_event_name: "PostToolUse",
        session_id: session,
        cwd: ctx.project,
        tool_name: "Skill",
        tool_input: %{skill: name}
      }
    end

    defp compacted(ctx, session),
      do: %{
        hook_event_name: "SessionStart",
        source: "compact",
        session_id: session,
        cwd: ctx.project
      }

    @tag scenario: "coding-loop/FR-10305/S1"
    test "loading the skill or starting as the agent registers the session", ctx do
      assert {"", 0} = hook(skill(ctx, "plain", "lagrange-reviewer"))
      assert {"", 0} = hook(used(ctx, "plain", nil))
      refute client?(ctx, "plain")

      assert {"", 0} = hook(skill(ctx, "loaded", "gatehouse-openspec:lagrange-orchestrator"))
      assert {"", 0} = hook(skill(ctx, "bare", "lagrange-orchestrator"))

      started = %{
        hook_event_name: "SessionStart",
        source: "startup",
        session_id: "agent",
        cwd: ctx.project,
        agent_type: "gatehouse-openspec:lagrange-orchestrator"
      }

      assert {"", 0} = hook(started)

      for session <- ~w(loaded bare agent) do
        text =
          File.read!(Path.join(ctx.project, ".git/gatehouse/orchestrator-client-" <> session))

        assert {:ok, _, _} = DateTime.from_iso8601(String.trim(text))
      end

      # The Stop hook now holds the registered session to its inbox wait.
      stop = Path.expand("../priv/claude_plugin/scripts/orchestrator-stop.sh", __DIR__)
      input = JSON.encode!(%{hook_event_name: "Stop", session_id: "loaded", cwd: ctx.project})
      assert {out, 0} = System.cmd("bash", ["-c", ~s(printf '%s' "$1" | "$0"), stop, input])
      assert JSON.decode!(out)["decision"] == "block"
    end

    @tag scenario: "coding-loop/FR-10306/S1"
    test "every compaction of a client re-orients it, with no setting", ctx do
      assert {"", 0} = hook(skill(ctx, "loaded", "gatehouse-openspec:lagrange-orchestrator"))

      for _ <- 1..2 do
        assert {out, 0} = hook(compacted(ctx, "loaded"))
        text = context(out)

        for phrase <- [
              "gatehouse-openspec:lagrange-orchestrator skill again with the Skill tool",
              "brief --orchestrator before any other loop call",
              "MCP server (lagrange-loop) or over ssh",
              "inbox --for orchestrator --wait 600",
              "MEMORY.md"
            ],
            do: assert(text =~ phrase, phrase)

        refute text =~ "handoff"
      end

      assert {"", 0} = hook(compacted(ctx, "plain"))
      assert {"", 0} = hook(%{compacted(ctx, "loaded") | source: "startup"})

      # on_compaction keeps its hand-off on top.
      File.write!(
        Path.join(ctx.project, ".git/gatehouse/orchestrator-handoff.json"),
        JSON.encode!(%{on_compaction: true})
      )

      text = context(elem(hook(compacted(ctx, "loaded")), 0))
      assert text =~ "Skill tool"
      assert text =~ "handoff --reason compaction"
    end
  end

  describe "the skill" do
    @orchestrator Path.expand("../priv/claude_plugin/skills/lagrange-orchestrator", __DIR__)

    @tag scenario: "coding-loop/FR-199/S1"
    test "states the start and the hand-off" do
      skill = File.read!(Path.join(@orchestrator, "SKILL.md"))
      text = skill <> File.read!(Path.join(@orchestrator, "references/handoff.md"))

      for phrase <- [
            "brief --orchestrator",
            "handoff --check",
            "resume:",
            "hand-off tool",
            "never whole",
            "last line"
          ] do
        assert text =~ phrase, phrase
      end

      assert length(String.split(skill, "\n")) < 300
    end

    @tag scenario: "coding-loop/FR-199/S2"
    test "starts a session with the brief alone" do
      [_, start] =
        String.split(File.read!(Path.join(@orchestrator, "SKILL.md")), "## Start of a session")

      [start | _] = String.split(start, ~r/^## /m)
      [first_step] = Regex.run(~r/^1\. (.*?)(?=^2\. )/ms, start, capture: :all_but_first)

      assert first_step =~ ~r/^Loop mode: `brief --orchestrator`/
      for read <- ~w(status results roadmap metrics), do: refute(start =~ "`#{read}`", read)
    end

    @tag scenario: "coding-loop/FR-199/S3"
    test "states the concurrency rules" do
      text =
        Enum.map_join(Path.wildcard(Path.join(@orchestrator, "**/*.md")), &File.read!/1)

      for phrase <- [
            "`rev`",
            "`stale`",
            "`already decided",
            "read the brief again",
            "the loop runs without the session"
          ] do
        assert String.downcase(text) =~ String.downcase(phrase), phrase
      end
    end
  end
end
