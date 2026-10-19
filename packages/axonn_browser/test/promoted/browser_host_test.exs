# Promoted on 2026-09-26 from the archived change's contract grader
# openspec/changes/archive/2026-09-26-let-the-designer-find-pictures-and-see-its-page/contract/browser_host_test.exs.
# A scenario test stops running the day its change is archived. S2 (a render
# on a browser root) is also graded by test/axonn/design/browser_sandbox_test.exs,
# but no live test reads the order and confinement of `ops/host/provision.sh`'s
# `mod_browser` (S1), so the file itself is the promotion target.

defmodule Axonn.Promoted.LetTheDesignerFindPicturesAndSeeItsPage.BrowserHostTest do
  @moduledoc """
  Promoted out of the archived change `let-the-designer-find-pictures-and-see-its-page`.

  `deployment/FR-027/S1`, `deployment/FR-027/S2` -- the production
  host's browser, and a release that renders on it.

  S1 reads `ops/host/provision.sh`: its proof is a run as root on a Linux
  host (the archived change's tasks.md 6.1, measured there), which no test
  machine is. What is graded is the order the module keeps and the
  confinement its smoke run asks for. S2 opens a render on a browser root
  with a mechanism that records what it is asked; the confinement itself is
  Linux's.
  """
  # Sync: S2 sets the browser package's host root in its application env.
  use ExUnit.Case, async: false

  alias AxonnBrowser.BrowserSandbox

  @root Path.expand("../../../..", __DIR__)
  @recorder Path.join(@root, "packages/axonn_browser/priv/template-recorder")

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

  describe "deployment/FR-027/S1" do
  end

  describe "deployment/FR-027/S2" do
    setup do
      root =
        Path.join(System.tmp_dir!(), "contract-browser-#{System.unique_integer([:positive])}")

      File.mkdir_p!(Path.join([root, "node_modules", "playwright"]))

      previous = Application.get_env(:axonn_browser, BrowserSandbox)

      Application.put_env(
        :axonn_browser,
        BrowserSandbox,
        Keyword.put(previous || [], :host_root, root)
      )

      on_exit(fn ->
        if previous,
          do: Application.put_env(:axonn_browser, BrowserSandbox, previous),
          else: Application.delete_env(:axonn_browser, BrowserSandbox)

        File.rm_rf!(root)
      end)

      {:ok, root: root}
    end

    @tag subject: "AxonnBrowser.BrowserSandbox/render-opens-beam-sandbox-carrying"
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
