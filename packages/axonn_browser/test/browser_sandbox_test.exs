defmodule AxonnBrowser.BrowserSandboxTest do
  @moduledoc """
  The host-browser half of `AxonnBrowser.BrowserSandbox`: what a production
  host with no Docker (`AXONN_BROWSER_ROOT`) is told to run, and what it finds
  in the run directory. The confinement itself is Linux's and is proved by
  `ops/host/provision.sh` `mod_browser`'s smoke run; here the mechanism is a
  stand-in that records what it was asked.
  """
  # Sync: the browser root is application configuration.
  use ExUnit.Case, async: false

  alias AxonnBrowser.BrowserSandbox

  @recorder Path.expand("../priv/template-recorder", __DIR__)

  defmodule Mechanism do
    @moduledoc false
    @behaviour ExSandbox.Mechanism

    @impl true
    def required_capabilities, do: []
    @impl true
    def provision(sandbox), do: {:ok, sandbox}
    @impl true
    def start(sandbox), do: {:ok, sandbox}
    @impl true
    def stop(sandbox), do: {:ok, sandbox}
    @impl true
    def destroy(_sandbox), do: :ok
    @impl true
    def status(_sandbox), do: {:ok, :running}
    @impl true
    def list_running, do: {:ok, []}
    @impl true
    def usage(_sandbox), do: {:ok, %{}}

    @impl true
    def execute(sandbox, command, _opts \\ []) do
      send(self(), {:executed, sandbox.workspace_path, command})
      {:ok, %{exit_status: 0, stdout: "", stderr: ""}}
    end
  end

  setup do
    previous = Application.get_env(:axonn_browser, BrowserSandbox)
    on_exit(fn -> restore(previous) end)

    root = Path.join(System.tmp_dir!(), "browser-root-#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf!(root) end)

    {:ok, root: root}
  end

  defp restore(nil), do: Application.delete_env(:axonn_browser, BrowserSandbox)
  defp restore(previous), do: Application.put_env(:axonn_browser, BrowserSandbox, previous)

  defp host(root), do: Application.put_env(:axonn_browser, BrowserSandbox, host_root: root)

  defp install(root), do: File.mkdir_p!(Path.join([root, "node_modules", "playwright"]))

  @tag subject: "AxonnBrowser.BrowserSandbox.node/2"
  test "without a browser root the Docker image's scripts are named (deployment/FR-027/S2)" do
    Application.delete_env(:axonn_browser, BrowserSandbox)

    assert BrowserSandbox.node("render.mjs", ["/workspace"]) ==
             {"node", ["/opt/recorder/render.mjs", "/workspace"]}
  end

  @tag subject: "AxonnBrowser.BrowserSandbox.available?/0"
  test "a root with no Playwright in it is not a browser (deployment/FR-027/S2)", %{root: root} do
    host(root)

    refute BrowserSandbox.available?()
    assert {:error, {:browser_absent, ^root}} = BrowserSandbox.ensure_image()

    install(root)
    assert BrowserSandbox.available?()
    assert :ok = BrowserSandbox.ensure_image()
  end

  @tag subject: "AxonnBrowser.BrowserSandbox.workspace/1/run-browser-root-carries-this"
  test "a run on a browser root carries this release's scripts and finds the browser (deployment/FR-027/S2)",
       %{root: root} do
    host(root)
    install(root)
    dir = BrowserSandbox.workspace("browser-sandbox-test")

    assert {:ok, session} = BrowserSandbox.open(dir, mechanism: Mechanism, owner_ref: "test")

    for script <- ["render.mjs", "record.mjs"] do
      assert File.read!(Path.join([dir, ".runner", script])) ==
               File.read!(Path.join(@recorder, script))
    end

    for staged <- Path.wildcard(Path.join([dir, ".runner", "*.mjs"])),
        [_, import] <- Regex.scan(~r/from "\.\/([^"]+)"/, File.read!(staged)) do
      assert File.exists?(Path.join([dir, ".runner", import])),
             "#{Path.basename(staged)} imports ./#{import}, which the run does not carry"
    end

    assert {:ok, target} = File.read_link(Path.join([dir, ".runner", "node_modules"]))
    assert target == Path.join(root, "node_modules")
    assert %{access: :read_write} = File.stat!(Path.join([dir, ".runner", "tmp"]))

    command = BrowserSandbox.node("render.mjs", ["/workspace"])
    assert :ok = BrowserSandbox.exec(session, command, 1_000)
    assert_received {:executed, ^dir, {"env", args}}

    assert "PLAYWRIGHT_BROWSERS_PATH=#{Path.join(root, "ms-playwright")}" in args
    assert "TMPDIR=/workspace/.runner/tmp" in args
    assert Enum.take(args, -3) == ["node", "/workspace/.runner/render.mjs", "/workspace"]

    assert :ok = BrowserSandbox.close(session, "test")
    refute File.exists?(dir)
  end
end
