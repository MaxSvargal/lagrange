defmodule Lagrange.Engine.ManifestPlatformToolsTest do
  @moduledoc "`Engine.Manifest` lists the platform's own tool server, never a declared one (`model-access/FR-073`)."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Manifest
  alias Lagrange.Engine.Roles.Context

  defmodule Scene do
    @moduledoc false
    @behaviour Lagrange.Engine.McpServer
    @impl true
    def name, do: "scene"
    @impl true
    def spec(_context), do: %{command: "/bin/true"}
  end

  defp entry(token, opts) do
    context = %Context{
      run: nil,
      scope: nil,
      role_module: nil,
      stage: %{role: :manifest_probe, attempt: 1},
      tools: token,
      prompt: nil
    }

    Manifest.build(context, %{call: :execute, opts: opts}, nil)
  end

  @tag subject: "Lagrange.Engine.Manifest/declared-server-not-a-platform-tool"
  test "a stage with a grant and a declared server lists only the platform's server" do
    slug = Lagrange.Config.product_slug()

    config = %{
      "mcpServers" => %{
        slug => %{"type" => "http", "url" => "http://127.0.0.1:1/mcp/t"},
        "scene" => %{"type" => "http", "url" => "http://127.0.0.1:1/mcp/t/scene"}
      }
    }

    assert entry("t", mcp_servers: [Scene], mcp_config: config)["platform_tools"] == [slug]
    assert entry("t", mcp_servers: [Scene])["platform_tools"] == [slug]
  end

  @tag subject: "Lagrange.Engine.Manifest/declared-server-alone-no-platform-tool"
  test "a stage with a declared server and no grant lists no platform tool" do
    assert entry(nil, mcp_servers: [Scene])["platform_tools"] == []
  end
end
