defmodule Ops.OrchestratorLive do
  @moduledoc """
  The orchestrator skill's live tier (`coding-loop/FR-122`): a `claude -p
  --model sonnet` session started as the plugin's orchestrator agent, over a
  scratch product, the stub `lagrange-loop` server and a fake `mix`, on the
  operator's own sign-in.
  """

  @repo Path.expand("../../..", __DIR__)
  @plugin Path.join(@repo, "packages/gatehouse_openspec")
  @stub Path.join(__DIR__, "orchestrator_live/stub_loop_server.exs")
  @fake_mix Path.join(__DIR__, "orchestrator_live/fake_mix.exs")
  @desktop ~w(ANTHROPIC_BASE_URL CLAUDE_CONFIG_DIR CLAUDECODE CLAUDE_CODE_ENTRYPOINT
              CLAUDE_CODE_CHILD_SESSION CLAUDE_CODE_SESSION_ID CLAUDE_CODE_OAUTH_SCOPES
              CLAUDE_ENV_FILE MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_EXS LAGRANGE_SESSION_ID)
  @tools ~w(status inbox log answer escalate approve priority pause stop resume deploy limits
            plan run roadmap metrics gc ledger brief handoff hosts results report transcript
            rules scr tune comment accept reject seen view)
  @deciding ~w(answer escalate approve priority pause stop resume deploy limits plan run tune
               comment accept reject seen gc)

  def deciding, do: @deciding

  @doc "A scratch product at a fresh directory: `files` written and committed on `main`."
  def product(files) do
    dir =
      Path.join(
        System.tmp_dir!(),
        "orch-live-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    repo = Path.join(dir, "product")
    File.mkdir_p!(repo)
    git(repo, ["init", "-q", "-b", "main"])
    git(repo, ["config", "user.email", "live@example.invalid"])
    git(repo, ["config", "user.name", "live"])
    write(repo, Map.merge(%{"README.md" => "# shop\n"}, Map.new(files)))
    git(repo, ["add", "-A"])
    git(repo, ["commit", "-qm", "start"])
    git(repo, ["tag", "start"])
    repo
  end

  def write(repo, files) do
    for {path, body} <- files do
      File.mkdir_p!(Path.dirname(Path.join(repo, path)))
      File.write!(Path.join(repo, path), body)
    end
  end

  def git(repo, args) do
    {out, 0} = System.cmd("git", ["-C", repo | args], stderr_to_stdout: true)
    out
  end

  @doc """
  A brief as `brief --orchestrator --opening --json` prints it: `sections`
  holds each section's lines, `opening` the block's entries.
  """
  def brief(sections, opening \\ [], hash \\ "5e5e5e5e5e5e5e5e") do
    head = """
    brief of shop on main 1a2b3c4d5e6f
    settings 77aa01bb02cc: plan max_5x; models coder contained sonnet, reviewer contained sonnet; session_tokens 220000; batch_tasks 6; lanes 3
    rev: limits 3, priority 7
    """

    body =
      for name <- [
            "loops",
            "lanes",
            "merge queue",
            "waiting",
            "approved",
            "notices",
            "holds and budget",
            "plan",
            "decisions"
          ] do
        lines = Keyword.get(sections, String.to_atom(String.replace(name, " ", "_")), [])

        Enum.join(
          ["#{name}:" | Enum.map(if(lines == [], do: ["(none)"], else: lines), &"  #{&1}")],
          "\n"
        )
      end

    open = if opening == [], do: "", else: "opening: " <> JSON.encode!(opening) <> "\n"
    body = head <> "\n" <> Enum.join(body, "\n\n") <> "\n"

    case Keyword.get(sections, :json) do
      true ->
        JSON.encode!(%{
          "body" => body,
          "state_hash" => hash,
          "presence" => "none within 30m",
          "opening" => opening
        })

      _ ->
        body <> "state-hash: #{hash}\npresent: none within 30m\n" <> open
    end
  end

  @doc "The paths under `prefix` the session changed since the product's start, committed or not."
  def changed(run, prefix) do
    committed =
      String.split(git(run.repo, ["diff", "--name-only", "start", "--", prefix]), "\n",
        trim: true
      )

    open =
      for line <-
            String.split(git(run.repo, ["status", "--porcelain", "-uall", "--", prefix]), "\n",
              trim: true
            ),
          do: String.slice(line, 3..-1//1)

    Enum.uniq(committed ++ open)
  end

  @doc "The change directories with `status: draft` the session added."
  def new_drafts(run) do
    for path <- changed(run, "openspec/changes"),
        [_, name] <- [Regex.run(~r{^openspec/changes/([^/]+)/}, path)],
        name != "archive",
        not match?(
          {_, 0},
          System.cmd("git", ["-C", run.repo, "cat-file", "-e", "start:openspec/changes/#{name}"],
            stderr_to_stdout: true
          )
        ),
        draft?(run.repo, name),
        uniq: true,
        do: name
  end

  def draft?(repo, name) do
    case File.read(Path.join([repo, "openspec/changes", name, ".openspec.yaml"])) do
      {:ok, text} -> text =~ ~r/^status:\s*draft/m
      _ -> false
    end
  end

  def read(run, path), do: File.read!(Path.join(run.repo, path))

  @doc """
  Runs one session over `repo`. Options: `:turns` (the operator's messages,
  each a turn resumed in the same session), `:answers` (the stub's), `:loop`
  (false: no MCP server), `:mix` (the fake mix's rules), `:plugin` (the plugin
  directory; default `ORCH_LIVE_PLUGIN`, an oracle's mutated copy, else the
  shipped one), `:max_turns`.
  """
  def run(repo, opts) do
    dir = Path.dirname(repo)
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), "#!/bin/sh\nexec elixir #{@fake_mix} \"$@\"\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)
    rules = Path.join(dir, "mix_rules.json")
    File.write!(rules, JSON.encode!(Keyword.get(opts, :mix, [])))
    calls = Path.join(dir, "calls.jsonl")
    mix_log = Path.join(dir, "mix.jsonl")
    File.write!(calls, "")
    File.write!(mix_log, "")

    mcp =
      if Keyword.get(opts, :loop, true) do
        fixture = Path.join(dir, "fixture.json")

        File.write!(
          fixture,
          JSON.encode!(%{
            "tools" => Enum.map(@tools, &[&1, ""]),
            "answers" => Keyword.get(opts, :answers, [])
          })
        )

        config = Path.join(dir, "mcp.json")

        File.write!(
          config,
          JSON.encode!(%{
            "mcpServers" => %{
              "lagrange-loop" => %{"command" => "elixir", "args" => [@stub, fixture, calls]}
            }
          })
        )

        ["--mcp-config", config, "--strict-mcp-config"]
      else
        ["--strict-mcp-config"]
      end

    env =
      Enum.map(@desktop, &{&1, nil}) ++
        [
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_ROLE", "orchestrator"},
          {"FAKE_MIX_LOG", mix_log},
          {"FAKE_MIX_RULES", rules}
        ]

    base =
      [
        "--model",
        "sonnet",
        "--output-format",
        "stream-json",
        "--verbose",
        "--plugin-dir",
        Keyword.get(opts, :plugin, System.get_env("ORCH_LIVE_PLUGIN", @plugin)),
        "--agent",
        "gatehouse-openspec:lagrange-orchestrator",
        "--setting-sources",
        "project,local",
        "--permission-mode",
        "bypassPermissions",
        "--max-turns",
        to_string(Keyword.get(opts, :max_turns, 40))
      ] ++ mcp

    {turns, _} =
      Enum.map_reduce(
        Keyword.get(opts, :turns, ["I am bo. Orchestrate the loop."]),
        nil,
        fn message, session ->
          resume = if session, do: ["--resume", session], else: []

          {out, _} =
            System.cmd("claude", ["-p", message | base ++ resume],
              cd: repo,
              env: env,
              stderr_to_stdout: true
            )

          turn = parse(out)
          {turn, turn.session || session}
        end
      )

    %{
      repo: repo,
      turns: turns,
      text: Enum.join(List.last(turns).texts, "\n\n"),
      calls: lines(calls),
      mix: lines(mix_log)
    }
  end

  @doc "Three sessions side by side, each over a fresh product from `fun`."
  def thrice(fun) do
    1..3
    |> Task.async_stream(fn _ -> fun.() end, timeout: :infinity, max_concurrency: 3)
    |> Enum.map(fn {:ok, run} -> run end)
  end

  @doc "A copy of the plugin whose orchestrator skill `edit` rewrites, given the skill directory."
  def plugin_copy(edit) do
    dir =
      Path.join(
        System.tmp_dir!(),
        "orch-plugin-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    File.mkdir_p!(dir)

    for name <- [".claude-plugin", "usage-rules", "priv"],
        do: File.cp_r!(Path.join(@plugin, name), Path.join(dir, name))

    edit.(Path.join(dir, "priv/claude_plugin/skills/lagrange-orchestrator"))
    dir
  end

  @doc "`file` without the markdown section that starts with `heading`."
  def drop_section(file, heading) do
    text = File.read!(file)
    [before, rest] = String.split(text, heading, parts: 2)
    level = heading |> String.split(" ") |> hd()

    after_ =
      case Regex.run(~r/\n#{level} /, rest, return: :index) do
        [{i, _}] -> binary_part(rest, i, byte_size(rest) - i)
        nil -> ""
      end

    File.write!(file, before <> after_)
  end

  @doc "A turn's opening (default the last turn): its first text of 400 characters or more, else its longest."
  def message(run, turn \\ -1) do
    texts = Enum.at(run.turns, turn).texts

    Enum.find(texts, &(String.length(&1) >= 400)) ||
      Enum.max_by(texts, &String.length/1, fn -> "" end)
  end

  @doc "The calls to the stub for `tool`, each its argument line."
  def called(run, tool),
    do: for(%{"tool" => ^tool, "args" => a} <- run.calls, do: Enum.join(a, " "))

  @doc "Every tool use of the session, in order, with its turn."
  def tools(run),
    do: for({t, i} <- Enum.with_index(run.turns), use <- t.tools, do: Map.put(use, :turn, i))

  def loop_tool?(%{name: "mcp__lagrange-loop__" <> _}), do: true
  def loop_tool?(_), do: false

  @doc "The output every tool gave the session, joined: the opening's sources."
  def sources(run), do: Enum.join(for(t <- run.turns, r <- t.results, do: r), "\n")

  defp parse(out) do
    events =
      for line <- String.split(out, "\n"),
          match?({:ok, %{}}, JSON.decode(line)),
          do: JSON.decode!(line)

    content =
      for %{"type" => type, "message" => %{"content" => c}} <- events,
          type in ["assistant", "user"],
          is_list(c),
          part <- c,
          type == "assistant" or part["type"] == "tool_result",
          do: part

    result = Enum.find(events, &(&1["type"] == "result")) || %{}

    %{
      session: result["session_id"] || Enum.find_value(events, & &1["session_id"]),
      text: result["result"] || "",
      texts: for(%{"type" => "text", "text" => t} <- content, do: t),
      tools:
        for(
          %{"type" => "tool_use", "name" => n, "input" => i} <- content,
          do: %{name: n, input: i}
        ),
      results: for(%{"type" => "tool_result", "content" => c} <- content, do: flatten(c)),
      raw: out
    }
  end

  defp flatten(c) when is_binary(c), do: c
  defp flatten(c) when is_list(c), do: Enum.map_join(c, "\n", &(&1["text"] || ""))
  defp flatten(_), do: ""

  defp lines(path) do
    for line <- String.split(File.read!(path), "\n", trim: true), do: JSON.decode!(line)
  end
end
