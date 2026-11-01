# Promoted from openspec/changes/reach-models-over-api/contract/api_loop_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Promoted.ReachModelsOverApi.ApiLoopTest do
  @moduledoc """
  `model-access/FR-050/S1` -- one profile, either kind, the same tool set.
  `model-access/FR-050/S2` -- a shell tool runs confined.
  `model-access/FR-050/S3` -- every model call is traced.
  `model-access/FR-050/S4` -- cancellation ends the loop within the bound.

  The provider is a `Req.Test` stub speaking the Messages API's event stream;
  the loop, its tools, the sandbox and the ledger are real.
  """
  use Lagrange.Platform.DataCase, async: true
  use Lagrange.ModelAccess.TestSupport.DelegatedCliCase

  @moduletag :capture_log
  @moduletag :platform_ports

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Metering
  alias Lagrange.ModelAccess.Api
  alias Lagrange.ModelAccess.Api.Tools
  alias Lagrange.ModelAccess.Cli
  alias Lagrange.ModelAccess.Cli.Args
  alias Lagrange.ModelAccess.Cli.Grants
  alias Lagrange.ModelAccess.Cli.Invoke
  alias Lagrange.ModelAccess.EngineHarness
  alias Lagrange.ModelAccess.TestSupport.Eventually

  defmodule InspectTool do
    @moduledoc false
    def definition,
      do: %{
        "name" => "inspect_app",
        "description" => "Inspect the app.",
        "inputSchema" => %{"type" => "object"}
      }
  end

  defmodule VariantTools do
    @moduledoc false
    @behaviour Lagrange.Engine.Mcp.Scope
    @impl true
    def tools(_grant), do: [InspectTool]
  end

  setup %{storage_path: root} do
    start_supervised!(Grants)
    with_config(:lagrange_engine, [{Lagrange.Engine.Mcp, scopes: [variant: VariantTools]}])

    with_config(:lagrange_model_access, [
      {Api, api_key: nil, req_options: [plug: {Req.Test, Api}, retry: false]}
    ])

    storage = Path.join(root, "tenant-a")
    workspace = Path.join(storage, "workspace")
    File.mkdir_p!(workspace)

    {:ok,
     root: root,
     paths: %{storage_path: storage, cwd: workspace},
     attribution: %{tenant_ref: Ash.UUID.generate(), stage_ref: "stage-1"}}
  end

  defp script(replies) do
    {:ok, agent} = Agent.start_link(fn -> {replies, []} end)

    Req.Test.stub(Api, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)

      {n, reply} =
        Agent.get_and_update(agent, fn {[reply | rest], seen} ->
          {{length(seen) + 1, reply}, {rest, [JSON.decode!(body) | seen]}}
        end)

      conn
      |> Plug.Conn.put_resp_content_type("text/event-stream")
      |> Plug.Conn.send_resp(200, sse(n, reply))
    end)

    agent
  end

  defp requests(agent), do: agent |> Agent.get(&elem(&1, 1)) |> Enum.reverse()

  defp sse(n, reply) do
    {block, delta, stop} =
      case reply do
        {:text, text} ->
          {%{type: "text", text: ""}, %{type: "text_delta", text: text}, "end_turn"}

        {:tool, name, input} ->
          {%{type: "tool_use", id: "toolu_#{n}", name: name, input: %{}},
           %{type: "input_json_delta", partial_json: JSON.encode!(input)}, "tool_use"}
      end

    [
      {"message_start",
       %{
         type: "message_start",
         message: %{
           id: "msg_#{n}",
           model: "claude-sonnet-5-5",
           usage: %{input_tokens: 100 * n, output_tokens: 1}
         }
       }},
      {"content_block_start", %{type: "content_block_start", index: 0, content_block: block}},
      {"content_block_delta", %{type: "content_block_delta", index: 0, delta: delta}},
      {"content_block_stop", %{type: "content_block_stop", index: 0}},
      {"message_delta",
       %{type: "message_delta", delta: %{stop_reason: stop}, usage: %{output_tokens: 10 * n}}},
      {"message_stop", %{type: "message_stop"}}
    ]
    |> Enum.map_join(fn {event, data} -> "event: #{event}\ndata: #{JSON.encode!(data)}\n\n" end)
  end

  defp raws(events), do: Enum.map(events, &Wire.raw/1)

  defp tool_results(events) do
    for %{"type" => "user", "message" => %{"content" => content}} <- raws(events),
        %{"type" => "tool_result"} = result <- content,
        do: result
  end

  @tag scenario: "model-access/FR-050/S1"
  @tag subject: "model-access/FR-050/S1/a-narrowed-profile-offers-the-same-tool"
  test "a narrowed profile offers the same tool names on either kind", ctx do
    token = Grants.grant(Ash.UUID.generate(), ctx.paths.cwd)
    on_exit(fn -> Grants.revoke(token) end)

    profile = [tools: ["Read", "Grep", "Bash", "Edit"], disallowed_tools: ["Bash"]]

    argv = Args.pinned_config_args(profile)
    listed = argv |> Enum.at(Enum.find_index(argv, &(&1 == "--tools")) + 1) |> String.split(",")

    {:ok, %{"tools" => platform}} =
      Lagrange.Engine.Mcp.handle(
        "POST",
        token,
        JSON.encode!(%{"jsonrpc" => "2.0", "id" => 1, "method" => "tools/list"})
      )
      |> elem(1)
      |> JSON.decode!()
      |> Map.fetch("result")

    assert platform != []

    cli =
      (listed -- profile[:disallowed_tools]) ++
        Enum.map(platform, &("mcp__#{Lagrange.Config.product_slug()}__" <> &1["name"]))

    agent = script([{:text, "done"}])

    assert {:ok, %{events: events}} =
             Api.invoke(
               "list the tools",
               ctx.paths,
               profile ++ [api_key: "test", tool_grant: token]
             )

    [init | _] = raws(events)
    assert Enum.sort(init["tools"]) == Enum.sort(cli)
    assert [%{"tools" => offered}] = requests(agent)
    assert Enum.sort(Enum.map(offered, & &1["name"])) == Enum.sort(cli)
  end

  @tag scenario: "model-access/FR-050/S1"
  @tag subject: "model-access/FR-050/S1/a-refusal-under-the-old-server-name"
  test "a refusal under the old server name still narrows the platform tool", ctx do
    token = Grants.grant(Ash.UUID.generate(), ctx.paths.cwd)
    on_exit(fn -> Grants.revoke(token) end)

    prefix = "mcp__#{Lagrange.Config.product_slug()}__"
    offered = Tools.names(Tools.definitions([], token))
    name = Enum.find(offered, &String.starts_with?(&1, prefix))
    old_name = String.replace_prefix(name, prefix, "mcp__axonn__")

    refute name in Tools.names(Tools.definitions([disallowed_tools: [old_name]], token))
  end

  @tag scenario: "model-access/FR-050/S2"
  @tag subject: "model-access/FR-050/S2/a-shell-read-of-a-path-the"
  test "a shell read of a path the sandbox denies is a failed result, and the loop goes on",
       ctx do
    secret = Path.join([ctx.root, "tenant-b", "secret.txt"])
    File.mkdir_p!(Path.dirname(secret))
    File.write!(secret, "TENANT-B-SECRET")

    agent = script([{:tool, "Bash", %{"command" => "cat #{secret}"}}, {:text, "it was refused"}])

    assert {:ok, %{text: "it was refused", events: events}} =
             Api.invoke("read the other tenant's file", ctx.paths, api_key: "test")

    assert [%{"is_error" => true, "content" => output}] = tool_results(events)
    refute output =~ "TENANT-B-SECRET"
    assert output =~ ~r/not permitted|denied|No such file/i
    assert length(requests(agent)) == 2
  end

  @tag scenario: "model-access/FR-050/S3"
  @tag subject: "model-access/FR-050/S3/three-model-calls-are-three-priced-call"
  test "three model calls are three priced call records with model and prompt version", ctx do
    File.write!(Path.join(ctx.paths.cwd, "a.txt"), "alpha")

    script([
      {:tool, "Read", %{"file_path" => "a.txt"}},
      {:tool, "LS", %{"path" => "."}},
      {:text, "read it"}
    ])

    assert {:ok, %{events: events}} =
             Invoke.invoke_metered(
               Api,
               "read a.txt",
               ctx.paths,
               [api_key: "test", system: ["You build apps."]],
               ctx.attribution
             )

    [%{"prompt_version" => version} | _] = raws(events)
    assert :ok = Lagrange.Platform.Test.settle()

    records =
      Metering.list_consumption!(
        authorize?: false,
        query: [filter: [tenant_ref: ctx.attribution.tenant_ref]]
      )

    calls = Enum.filter(records, &(&1.unit == :requests))
    assert length(calls) == 3

    for call <- calls do
      assert call.backend_kind == :api
      assert call.model_ref == "claude-sonnet-5-5"
      assert call.prompt_version == version
      assert call.measurement == :platform_observed
      assert Decimal.gt?(call.amount, 0)

      identity = String.replace_suffix(call.source_event_id, ":requests", "")

      units =
        for r <- records, String.starts_with?(r.source_event_id, identity <> ":"), do: r.unit

      assert :input_tokens in units and :output_tokens in units
    end
  end

  @tag scenario: "model-access/FR-050/S4"
  @tag subject: "model-access/FR-050/S4/an-interrupt-during-a-tool-call-ends"
  test "an interrupt during a tool call ends the loop within the bound, and the command with it",
       ctx do
    marker = "29.#{System.unique_integer([:positive])}"
    script([{:tool, "Bash", %{"command" => "sleep #{marker}"}}, {:text, "never asked"}])

    running = fn ->
      match?({_out, 0}, System.cmd("pgrep", ["-f", "sleep #{marker}"], stderr_to_stdout: true))
    end

    task =
      Task.async(fn ->
        Invoke.invoke_metered(Api, "wait", ctx.paths, [api_key: "test"], ctx.attribution)
      end)

    assert Eventually.holds?(running, timeout: 10_000)

    started = System.monotonic_time(:millisecond)
    Cli.interrupt(task.pid)

    assert {:interrupted, :interrupted, events} = Task.await(task, Cli.escalation_ms() + 2_000)
    assert System.monotonic_time(:millisecond) - started <= Cli.escalation_ms()

    assert %{"type" => "result", "subtype" => "error_during_execution"} = List.last(raws(events))
    assert Eventually.holds?(fn -> not running.() end, timeout: 5_000)
  end

  @tag subject: "model-access/FR-050/loop-s-stream-reads-as"
  test "the loop's stream reads as the harness's: init first, a classified result last", ctx do
    script([{:tool, "LS", %{"path" => "."}}, {:text, "listed"}])

    assert {:ok, %{events: events}} = Api.invoke("list", ctx.paths, api_key: "test")

    raws = raws(events)
    assert %{"type" => "system", "subtype" => "init"} = hd(raws)
    assert EngineHarness.result_line?(List.last(raws))
    assert {{:ok, :success}, _account} = EngineHarness.classify_result(List.last(raws))
    assert Enum.any?(raws, &(EngineHarness.tool_events(&1) != []))
    assert {:ok, %{input_tokens: _}} = Cli.Events.extract_usage(List.last(raws))
  end
end
