defmodule LagrangeBrowser.BrowserSandboxTest do
  @moduledoc """
  The host-browser half of `LagrangeBrowser.BrowserSandbox`: what a production
  host with no Docker is told to run, and what it finds
  in the run directory. The confinement itself is Linux's and is proved by
  the `runtime` role's browser smoke run; here the mechanism is a
  stand-in that records what it was asked.
  """
  # Sync: app_env -- the browser root is application configuration.
  use ExUnit.Case, async: false
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias LagrangeBrowser.BrowserSandbox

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

  defmodule Admission do
    @moduledoc false

    def admit(mechanism, sandbox) do
      send(self(), {:admitted, mechanism, sandbox.memory_limit_mb})

      case Process.get(:admission_answer, :admit) do
        :admit -> {:ok, :holder}
        :refuse -> {:error, :no_capacity}
      end
    end

    def admit(mechanism, sandbox, opts) do
      send(self(), {:admitted_within, opts[:wait_ms]})
      admit(mechanism, sandbox)
    end

    def discharge(holder) do
      send(self(), {:discharged, holder})
      :ok
    end
  end

  setup %{tmp_dir: root} do
    previous = Application.get_env(:lagrange_browser, BrowserSandbox)
    on_exit(fn -> restore(previous) end)

    {:ok, root: root}
  end

  defp restore(nil), do: Application.delete_env(:lagrange_browser, BrowserSandbox)
  defp restore(previous), do: Application.put_env(:lagrange_browser, BrowserSandbox, previous)

  defp host(root), do: Application.put_env(:lagrange_browser, BrowserSandbox, host_root: root)

  defp install(root), do: File.mkdir_p!(Path.join([root, "node_modules", "playwright"]))

  @tag subject: "LagrangeBrowser.BrowserSandbox.node/2"
  test "without a browser root the Docker image's scripts are named" do
    Application.delete_env(:lagrange_browser, BrowserSandbox)

    assert BrowserSandbox.node("render.mjs", ["/workspace"]) ==
             {"node", ["/opt/recorder/render.mjs", "/workspace"]}
  end

  @tag subject: "LagrangeBrowser.BrowserSandbox.available?/0"
  test "a root with no Playwright in it is not a browser", %{
    root: root
  } do
    host(root)

    refute BrowserSandbox.available?()
    assert {:error, {:browser_absent, ^root}} = BrowserSandbox.ensure_image()

    install(root)
    assert BrowserSandbox.available?()
    assert :ok = BrowserSandbox.ensure_image()
  end

  @tag subject: "LagrangeBrowser.BrowserSandbox.workspace/1/run-browser-root-carries-this"
  test "a run on a browser root carries this release's scripts and finds the browser",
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

  @tag criterion: "sandbox/FR-283/S1"
  test "a run is admitted before it starts and gives its room back on close", %{root: root} do
    host(root)
    install(root)

    Process.put(:admission_answer, :refuse)
    refused = BrowserSandbox.workspace("browser-admission-refused")

    assert {:error, :no_capacity} =
             BrowserSandbox.open(refused,
               mechanism: Mechanism,
               owner_ref: "test",
               admission: Admission
             )

    assert_received {:admitted, Mechanism, _memory_mb}
    refute_received {:discharged, _holder}

    Process.put(:admission_answer, :admit)
    dir = BrowserSandbox.workspace("browser-admission")

    assert {:ok, session} =
             BrowserSandbox.open(dir,
               mechanism: Mechanism,
               owner_ref: "test",
               admission: Admission
             )

    assert_received {:admitted, Mechanism, memory_mb} when is_integer(memory_mb)
    refute_received {:discharged, _holder}

    assert :ok = BrowserSandbox.close(session, "test")
    assert_received {:discharged, :holder}
  end

  @tag criterion: "sandbox/FR-310/S2"
  test "a run opened with an admission wait passes it to the admission", %{root: root} do
    host(root)
    install(root)
    Process.put(:admission_answer, :refuse)

    assert {:error, :no_capacity} =
             BrowserSandbox.open(BrowserSandbox.workspace("browser-admission-wait"),
               mechanism: Mechanism,
               owner_ref: "test",
               admission: Admission,
               admission_wait_ms: 0
             )

    assert_received {:admitted_within, 0}
  end

  test "the package declares the libraries it encapsulates" do
    assert Application.get_env(:lagrange_browser, :lagrange_encapsulates) == [ExSandbox]
  end
end
