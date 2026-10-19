defmodule Axonn.Engine.StageToolsLiveTest do
  @moduledoc """
  `agents/FR-241`, D9, against the real CLI: a build role launched
  holding `inspect_app` is confined to the platform's egress proxy, and from
  there it still reaches both the model and the tool.

  The contract suite grades the launch options with a stubbed driver.
  What only the real child can show is that those options work together: the
  model endpoint through `HTTPS_PROXY`, and the platform's MCP server on the
  same loopback port, with nothing else reachable. A confinement that refused
  either would fail the stage with no tool call and no reply.

  The grant names a run with no sandbox, so the tool answers that
  there is nothing to inspect yet. The round trip is what is graded here, not
  the read.
  """
  # keep:needs-lib-seam -- swaps (dynamic:key)
  # Sync: `put_config/2` swaps the storage root, which is global.
  use Axonn.Platform.DataCase, async: false
  import Axonn.ModelAccess.TestSupport.Config, only: [put_config: 2]

  @moduletag :integration_cli
  @moduletag timeout: 180_000
  @moduletag :capture_log

  alias Axonn.ModelAccess.Cli
  alias Axonn.ModelAccess.Cli.Egress
  alias Axonn.ModelAccess.Cli.Grants
  alias Axonn.Storage.Filesystem

  setup do
    root =
      Path.join([
        System.tmp_dir!(),
        "stage-tools-live",
        "root-#{System.unique_integer([:positive])}"
      ])

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf(root) end)
    put_config(Filesystem, root: root)

    n = System.unique_integer([:positive])

    attribution = %{
      tenant_ref: "tenant-#{n}",
      run_ref: "run-#{n}",
      environment_ref: "env-#{n}",
      interaction_ref: "stage-#{n}:execute"
    }

    {:ok, storage_path} = Filesystem.run_path(attribution)
    {:ok, cwd} = Filesystem.ensure_workspace(attribution)

    token = Grants.grant({:run, Ash.UUID.generate(), Ash.UUID.generate()})
    on_exit(fn -> Grants.revoke(token) end)

    credential = System.get_env("CLAUDE_CODE_OAUTH_TOKEN")
    if credential in [nil, ""], do: flunk("export CLAUDE_CODE_OAUTH_TOKEN for this tier")

    {:ok, paths: %{storage_path: storage_path, cwd: cwd}, token: token, credential: credential}
  end

  @tag subject: "Axonn.ModelAccess.Cli/coder-confined-proxy-reaches-model"
  test "a coder confined to the proxy reaches the model and calls inspect_app", ctx do
    assert Egress.port(), "the egress proxy is not running"

    opts =
      [
        mcp_config: Grants.mcp_config(ctx.token),
        env: [{"CLAUDE_CODE_OAUTH_TOKEN", ctx.credential}],
        deadline_ms: 120_000,
        max_turns: 4
      ]
      |> Egress.confine()

    assert opts[:egress] == {:loopback_only, Egress.port()}

    prompt = """
    Call the inspect_app tool once, with no arguments. Then reply with one
    line: the exact text the tool returned.
    """

    assert {:ok, %{text: text, events: events}} = Cli.invoke(prompt, ctx.paths, opts)

    calls =
      for %{raw: %{"type" => "assistant", "message" => %{"content" => content}}} <- events,
          %{"type" => "tool_use", "name" => name} <- content,
          do: name

    assert Enum.any?(calls, &String.ends_with?(&1, "inspect_app")),
           "the child never called inspect_app: #{inspect(calls)}; replied #{inspect(text)}"

    results =
      for %{raw: %{"type" => "user", "message" => %{"content" => content}}} <- events,
          %{"type" => "tool_result"} = result <- List.wrap(content),
          do: inspect(result)

    assert Enum.any?(results, &(&1 =~ "no sandbox to inspect")),
           "the tool's answer never reached the child: #{inspect(results)}"
  end
end
