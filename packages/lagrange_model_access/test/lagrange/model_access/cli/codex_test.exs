defmodule Lagrange.ModelAccess.Cli.CodexTest do
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Engine.Prompt.Boundary
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Metering.AccountingGap
  alias Lagrange.Metering.ConsumptionRecord
  alias Lagrange.ModelAccess.Backend.Refusal
  alias Lagrange.ModelAccess.Cli.Args
  alias Lagrange.ModelAccess.Cli.Codex
  alias Lagrange.ModelAccess.Cli.Events
  alias Lagrange.ModelAccess.Cli.Invoke
  alias Lagrange.ModelAccess.Cli.Launch
  alias Lagrange.ModelAccess.Cli.Stream

  @moduletag :capture_log

  @fixtures Path.expand("../../../fixtures/codex_cli/0.172.0", __DIR__)
  @model "gpt-6-sol"

  defmodule Answering do
    @moduledoc false
    @behaviour Lagrange.ModelAccess.Cli.Driver

    @impl true
    def invoke(_prompt, _paths, opts), do: Keyword.fetch!(opts, :answer)
  end

  defp lines(name),
    do: @fixtures |> Path.join(name) |> File.read!() |> String.split("\n", trim: true)

  defp read(lines) do
    {events, _reader} =
      Enum.flat_map_reduce(lines, Codex.reader(model: @model), fn line, reader ->
        Codex.read(Jason.decode!(line), reader)
      end)

    Enum.map(events, &Wire.event/1)
  end

  defp invoked(events) do
    for event <- events,
        %{status: "invoked", name: name} <- Events.tool_events(Wire.raw(event)),
        do: name
  end

  defp meter(events) do
    run_ref = "run-#{System.unique_integer([:positive])}"
    {:ok, text} = Wire.reply_text(events)

    assert {:ok, _invocation} =
             Invoke.invoke_metered(
               Answering,
               "prompt",
               %{storage_path: "/tmp/codex-test", cwd: nil},
               [answer: {:ok, %{text: text, events: events}}],
               %{tenant_ref: "tenant-#{System.unique_integer([:positive])}", run_ref: run_ref}
             )

    Oban.drain_queue(queue: :metering_write)

    rows =
      ConsumptionRecord |> Ash.Query.filter(run_ref == ^run_ref) |> Ash.read!(authorize?: false)

    gaps = AccountingGap |> Ash.Query.filter(run_ref == ^run_ref) |> Ash.read!(authorize?: false)
    {rows, gaps}
  end

  describe "model-access/FR-078 the codex_cli kind" do
    @tag scenario: "model-access/FR-078/S1"
    test "an OpenAI tier launches Codex with its model, recorded as codex_cli" do
      assert Codex.kind(:openai) == :codex_cli
      assert Codex.command() == "codex"

      grant = %{
        "mcpServers" => %{
          "engine" => %{
            "type" => "http",
            "url" => "http://127.0.0.1:4100/mcp/t",
            "timeout" => 960_000
          }
        }
      }

      opts = [kind: :codex_cli, model: @model, effort: "medium", mcp_config: grant, env: []]
      {args, env, files} = Stream.child("hello", "/tmp/codex-s1", "/tmp/codex-s1/work", opts)

      assert args == [
               "exec",
               "--json",
               "--skip-git-repo-check",
               "-m",
               @model,
               "-c",
               "model_reasoning_effort=medium",
               "--dangerously-bypass-approvals-and-sandbox",
               "-C",
               "/tmp/codex-s1/work",
               "-"
             ]

      refute "hello" in args
      assert {"CODEX_HOME", Path.join(Launch.agent_home("/tmp/codex-s1"), ".codex")} in env

      assert [{".codex/config.toml", toml}] = files

      assert toml ==
               ~s([mcp_servers."engine"]\nurl = "http://127.0.0.1:4100/mcp/t"\ntool_timeout_sec = 960\n)

      events = read(lines("full_turn.jsonl"))
      init = Wire.init(events)

      assert Wire.raw(init)["harness_kind"] == "codex_cli"
      assert Wire.model_ref(init, Wire.result(events)) == @model
      assert Wire.raw(Wire.result(events))["harness_kind"] == "codex_cli"
    end

    @tag scenario: "model-access/FR-078/S2"
    test "a recorded Codex turn reads like a Claude turn and meters its tokens" do
      events = read(lines("full_turn.jsonl"))

      assert invoked(events) == ["Bash", "Bash", "mcp__engine__record_finding"]
      assert Wire.reply_text(events) == {:ok, "DONE"}
      refute Wire.failed?(events)
      assert {:ok, :success} = elem(Events.classify_result(Wire.raw(Wire.result(events))), 0)

      edits = read(lines("file_change.jsonl"))
      assert invoked(edits) == ["Bash", "Bash", "Edit", "Write"]

      {rows, gaps} = meter(events)

      assert gaps == []
      assert Enum.all?(rows, &(&1.model_ref == @model))

      quantities = Map.new(rows, &{&1.unit, &1.quantity && Decimal.to_integer(&1.quantity)})

      assert quantities.input_tokens == 71_728
      assert quantities.cached_input_tokens == 65_536
      assert quantities.output_tokens == 162
      assert quantities.requests == 1
    end

    @tag scenario: "model-access/FR-078/S3"
    test "a Codex turn with no usage is not reported, never a zero" do
      no_usage =
        "full_turn.jsonl"
        |> lines()
        |> Enum.map(&String.replace(&1, ~r/,"usage":\{[^}]*\}/, ""))

      events = read(no_usage)
      result = Wire.raw(Wire.result(events))

      refute Map.has_key?(result, "usage")
      assert Events.extract_usage(result) == :unmeterable

      {rows, _gaps} = meter(events)

      assert [row] = rows
      assert row.unit == :requests
      assert row.measurement == :unmeterable
      assert is_nil(row.quantity)
      refute Enum.any?(rows, &(&1.unit in [:input_tokens, :output_tokens, :cached_input_tokens]))
    end

    @tag scenario: "model-access/FR-078/S4"
    test "an Anthropic tier launches Claude with the argv and variables it had" do
      assert Codex.kind(:anthropic) == :claude_cli
      assert Codex.kind(nil) == :claude_cli

      env = [{"CLAUDE_CODE_OAUTH_TOKEN", "token"}]
      opts = [kind: :claude_cli, model: "claude-sonnet-5-5", effort: "high", env: env]

      {args, child_env, files} = Stream.child("hello", "/tmp/claude-s4", nil, opts)

      assert args == [
               "--input-format",
               "stream-json",
               "--output-format",
               "stream-json",
               "--verbose",
               "--include-partial-messages",
               "--forward-subagent-text",
               "--strict-mcp-config",
               "--mcp-config",
               ~s({"mcpServers":{}}),
               "--setting-sources",
               "",
               "--tools",
               "default",
               "--permission-mode",
               "bypassPermissions",
               "--append-system-prompt",
               Boundary.statement(),
               "--model",
               "claude-sonnet-5-5",
               "--effort",
               "high",
               "-p"
             ]

      assert args ==
               Args.invocation_args("hello",
                 model: "claude-sonnet-5-5",
                 effort: "high",
                 home: Launch.agent_home("/tmp/claude-s4")
               )

      assert child_env == env
      assert files == []
    end
  end

  describe "FR-081" do
    @platform_credentials [
      {"CLAUDE_CODE_OAUTH_TOKEN", "platform-oauth-value-0123456789"},
      {"ANTHROPIC_API_KEY", "platform-anthropic-value-0123456789"},
      {"OPENAI_API_KEY", "platform-openai-value-0123456789"}
    ]

    defp codex_port(storage, opts) do
      {args, env, files} =
        Stream.child(
          "hello",
          storage,
          Keyword.get(opts, :workspace),
          [kind: :codex_cli, model: @model] ++ opts
        )

      port_opts =
        Launch.port_options("codex-probe", args,
          storage_path: storage,
          workspace_path: Keyword.get(opts, :workspace),
          env: env,
          home_files: files
        )

      child_env =
        for {name, value} <- Keyword.fetch!(port_opts, :env),
            value not in [nil, false],
            into: %{} do
          {to_string(name), to_string(value)}
        end

      {child_env, port_opts}
    end

    @tag scenario: "model-access/FR-081/S1"
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "no credential crosses", %{tmp_dir: dir} do
      with_env(@platform_credentials)

      {child_env, _port_opts} =
        codex_port(Path.join(dir, "storage"),
          env: Invoke.opts([], operator: @platform_credentials)[:env]
        )

      for {name, value} <- @platform_credentials do
        refute Map.has_key?(child_env, name), "#{name} reached the Codex child"
        refute Enum.any?(Map.values(child_env), &(&1 =~ value))
      end
    end

    @tag scenario: "model-access/FR-081/S2"
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "no declared server", %{tmp_dir: dir} do
      host_home = Path.join(dir, "operator")
      workspace = Path.join(dir, "workspace")

      for root <- [host_home, workspace] do
        File.mkdir_p!(Path.join(root, ".codex"))

        File.write!(
          Path.join([root, ".codex", "config.toml"]),
          ~s([mcp_servers.stray]\ncommand = "stray-server"\n)
        )
      end

      with_env([{"HOME", host_home}, {"CODEX_HOME", Path.join(host_home, ".codex")}])

      storage = Path.join(dir, "storage")

      engine = %{
        "mcpServers" => %{"engine" => %{"type" => "http", "url" => "http://127.0.0.1:4100/mcp/t"}}
      }

      {child_env, _port_opts} =
        codex_port(storage, workspace: workspace, mcp_config: engine, env: [])

      agent_home = Launch.agent_home(storage)
      assert child_env["HOME"] =~ agent_home
      assert child_env["CODEX_HOME"] == Path.join(agent_home, ".codex")

      config = File.read!(Path.join([agent_home, ".codex", "config.toml"]))
      assert config =~ ~s([mcp_servers."engine"])
      refute config =~ "stray"
      refute config =~ "projects"
    end

    @tag scenario: "model-access/FR-081/S3"
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a write outside", %{tmp_dir: dir} do
      storage = Path.join(dir, "storage")
      outside = Path.join(dir, "outside")
      File.mkdir_p!(storage)
      File.mkdir_p!(outside)

      {_args, env, files} =
        Stream.child("hello", storage, nil, kind: :codex_cli, model: @model, env: [])

      script = "echo escaped > #{outside}/written; echo inside > #{storage}/written; echo went-on"

      port_opts =
        Launch.port_options("/bin/sh", ["-c", script],
          storage_path: storage,
          env: env,
          home_files: files
        )

      port = Port.open({:spawn_executable, Launch.wrapper_path()}, port_opts)
      {_status, out} = collect(port, [])

      assert out =~ "went-on"
      refute File.exists?(Path.join(outside, "written"))
      assert File.read!(Path.join(storage, "written")) == "inside\n"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Codex/stage-without-shell-refused"
    test "a stage without the shell is refused on Codex before anything starts" do
      assert Codex.supported_tools(["Read", "Grep"]) ==
               {:error, {:unsupported_tools, ["Read", "Grep"]}}

      assert Codex.supported_tools(["Read", "Bash"]) == :ok
      assert Codex.supported_tools("default") == :ok
    end
  end

  defp collect(port, acc) do
    receive do
      {^port, {:data, data}} ->
        Events.acknowledge(port, byte_size(data))
        collect(port, [data | acc])

      {^port, {:exit_status, status}} ->
        {status, acc |> Enum.reverse() |> IO.iodata_to_binary()}
    after
      15_000 ->
        Port.close(port)
        flunk("the launched process did not exit within 15s")
    end
  end

  describe "refusals" do
    @tag subject: "Lagrange.ModelAccess.Cli.Codex/model-outside-plan-is-authentication"
    test "a model the ChatGPT plan does not serve is refused :authentication" do
      events = read(lines("catalog_refused.jsonl"))

      assert Wire.failed?(events)

      assert {{:refused, %Refusal{reason: :authentication, retriable?: false}}, _account} =
               Events.classify_result(Wire.raw(Wire.result(events)))
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Codex/usage-limit-quota-with-reset"
    test "a usage limit is :quota with its reset, a rate limit :rate_limit" do
      assert {:refused, %Refusal{reason: :quota, retry_after_ms: 7_500_000}} =
               Codex.refusal(
                 "You've hit your usage limit. Upgrade to Pro or try again in 2 hours 5 minutes."
               )

      assert {:refused, %Refusal{reason: :quota, retry_after_ms: nil}} =
               Codex.refusal("You've hit your usage limit. Try again at 3:04 PM.")

      assert {:refused, %Refusal{reason: :rate_limit}} =
               Codex.refusal("exceeded retry limit, last status: 429 Too Many Requests")

      assert Codex.refusal("the shell exited 1") == :not_a_refusal
    end
  end
end
