defmodule Lagrange.Promoted.LetTheDesignerFindPicturesAndSeeItsPage.BrowserHostTest do
  @moduledoc """
  Promoted out of the archived change `let-the-designer-find-pictures-and-see-its-page`.

  `axonn-deployment/FR-027/S1`, `axonn-deployment/FR-027/S2` -- the production
  host's browser, and a release that renders on it.

  S1 reads the `runtime` role's `browser-build.sh`: its proof is a run as root on a Linux
  host (the archived change's tasks.md 6.1, measured there), which no test
  machine is. What is graded is the order the module keeps and the
  confinement its smoke run asks for. S2 opens a render on a browser root
  with a mechanism that records what it is asked; the confinement itself is
  Linux's.
  """
  # Sync: app_env -- S2 sets the browser package's host root in its application env.
  use ExUnit.Case, async: false
  @moduletag :tmp_dir

  alias LagrangeBrowser.BrowserSandbox

  @root Path.expand("../../../..", __DIR__)
  @recorder Path.join(@root, "packages/lagrange_browser/priv/template-recorder")

  defmodule Recording do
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

  describe "axonn-deployment/FR-027/S2" do
    setup %{tmp_dir: root} do
      File.mkdir_p!(Path.join([root, "node_modules", "playwright"]))

      previous = Application.get_env(:lagrange_browser, BrowserSandbox)

      Application.put_env(
        :lagrange_browser,
        BrowserSandbox,
        Keyword.put(previous || [], :host_root, root)
      )

      on_exit(fn ->
        if previous,
          do: Application.put_env(:lagrange_browser, BrowserSandbox, previous),
          else: Application.delete_env(:lagrange_browser, BrowserSandbox)
      end)

      {:ok, root: root}
    end

    @tag subject: "LagrangeBrowser.BrowserSandbox/render-opens-beam-sandbox-carrying"
    test "a render opens a Beam sandbox carrying this release's scripts", %{root: root} do
      assert BrowserSandbox.default_mechanism() == ExSandbox.Mechanism.Beam
      assert :ok = BrowserSandbox.ensure_image()

      dir = BrowserSandbox.workspace("contract-browser-host")

      assert {:ok, session} =
               BrowserSandbox.open(dir, mechanism: Recording, owner_ref: "contract")

      for script <- ["render.mjs", "record.mjs"] do
        assert File.read!(Path.join([dir, ".runner", script])) ==
                 File.read!(Path.join(@recorder, script))
      end

      assert {:ok, link} = File.read_link(Path.join([dir, ".runner", "node_modules"]))
      assert link == Path.join(root, "node_modules")
      assert %{access: :read_write} = File.stat!(Path.join([dir, ".runner", "tmp"]))

      assert :ok =
               BrowserSandbox.exec(
                 session,
                 BrowserSandbox.node("render.mjs", ["/workspace"]),
                 1_000
               )

      assert_received {:executed, ^dir, {"env", args}}
      assert "PLAYWRIGHT_BROWSERS_PATH=#{Path.join(root, "ms-playwright")}" in args
      assert "TMPDIR=/workspace/.runner/tmp" in args
      assert Enum.take(args, -2) == ["/workspace/.runner/render.mjs", "/workspace"]

      assert :ok = BrowserSandbox.close(session, "contract")
    end
  end
end
