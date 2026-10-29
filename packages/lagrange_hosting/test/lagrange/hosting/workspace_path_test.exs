defmodule Lagrange.Hosting.WorkspacePathTest do
  @moduledoc """
  The host directory a sandbox is opened over.

  The workspace is the whole of how an agent's edit reaches a running server:
  the agent writes on the host, the container has the same bytes mounted, and
  `phoenix_live_reload` inside the container notices. Two directories that are
  *nearly* the same path produce a preview that never updates and a filesystem
  that looks correct from either side, so the path is derived once -- from the
  same function the agent's own workspace comes from -- rather than agreed on.

  ⚠️ The path is also a mount of the host's filesystem into a container. A
  caller who could name it could name any directory on this host, so the test
  that a supplied one is ignored is a confinement test, not a tidiness one.
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  @moduletag :tmp_dir
  # guards: unstated -- a sandbox opens over the agent's derived workspace, never a supplied path

  @moduletag :machine_global
  @moduletag shares: [:pg_cluster]

  alias Lagrange.Hosting.Provision
  alias Lagrange.Storage.Filesystem

  defmodule RecordingMechanism do
    @moduledoc false
    @behaviour ExSandbox.Mechanism

    def start_link, do: Agent.start_link(fn -> nil end, name: __MODULE__)
    def last_sandbox, do: Agent.get(__MODULE__, & &1)

    @impl true
    def required_capabilities, do: []

    @impl true
    def provision(sandbox) do
      Agent.update(__MODULE__, fn _ -> sandbox end)
      {:ok, %{sandbox | mechanism_ref: "mech-" <> sandbox.id}}
    end

    @impl true
    def start(sandbox), do: {:ok, sandbox}
    @impl true
    def stop(sandbox), do: {:ok, sandbox}
    @impl true
    def destroy(_sandbox), do: :ok
    @impl true
    def status(_sandbox), do: {:ok, :provisioned}
    @impl true
    def list_running, do: {:ok, []}
    @impl true
    def usage(_sandbox), do: {:ok, %{}}

    @impl true
    def execute(_sandbox, {_cmd, _args}, _opts \\ []),
      do: {:error, {:could_not_run, :not_supported}}
  end

  setup %{tmp_dir: tmp_dir} do
    root = Path.join(tmp_dir, "storage")
    storage = Lagrange.Config.get_env(:lagrange_storage, Filesystem, [])

    with_config(:lagrange_hosting, sandbox_mechanisms: %{recording: RecordingMechanism})
    with_config(:lagrange_storage, [{Filesystem, Keyword.put(storage, :root, root)}])
    start_supervised!(%{id: RecordingMechanism, start: {RecordingMechanism, :start_link, []}})

    %{root: root}
  end

  defp environment(overrides \\ %{}) do
    Map.merge(
      %{
        id: Ash.UUID.generate(),
        project_id: Ash.UUID.generate(),
        owner_ref: "tenant-#{System.unique_integer([:positive])}",
        target_stack: :recording,
        template_name: "recording",
        cpu_limit: 500,
        memory_limit_mb: 128,
        disk_quota_mb: 256
      },
      overrides
    )
  end

  describe "workspace_path/1" do
    @tag subject: "Lagrange.Hosting.Provision/directory-agent-s-own-workspace-resolves"
    test "is the directory the agent's own workspace resolves to", %{root: root} do
      environment = environment()

      assert {:ok, agent_workspace} =
               Filesystem.workspace_path(%{
                 tenant_ref: environment.owner_ref,
                 environment_ref: environment.id
               })

      assert Provision.workspace_path(environment) == agent_workspace
      assert String.starts_with?(agent_workspace, root)
    end

    @tag subject: "Lagrange.Hosting.Provision/creates-directory-because-mechanism-refuses"
    test "creates the directory, because the mechanism refuses to" do
      environment = environment()

      path = Provision.workspace_path(environment)

      assert File.dir?(path)
    end

    # The point is *before any agent has
    # run*: nothing else in the platform initializes a repository, so a
    # workspace that is not one from the moment it exists is one whose first
    # agent write has no baseline to be a change against, and `checkpoint/2`
    # would have nothing to commit onto.
    @tag subject: "Lagrange.Hosting.Provision/repository-before-anything-has-been-written"
    test "is a repository before anything has been written into it" do
      path = Provision.workspace_path(environment())

      {answer, 0} =
        System.cmd("git", ["rev-parse", "--git-dir"],
          cd: path,
          env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_NOSYSTEM", "1"}],
          stderr_to_stdout: true
        )

      assert String.trim(answer) == ".git",
             "a freshly provisioned workspace is not its own repository"
    end

    @tag subject: "Lagrange.Hosting.Provision/nil-host-configured-storage-root"
    test "is nil on a host with no configured storage root" do
      with_config(:lagrange_storage, [{Filesystem, []}])

      assert Provision.workspace_path(environment()) == nil
    end

    @tag subject: "Lagrange.Hosting.Provision/ignores-path-supplied-environment"
    test "ignores a path supplied on the environment", %{tmp_dir: tmp_dir, root: root} do
      elsewhere = Path.join(tmp_dir, "elsewhere")
      path = Provision.workspace_path(environment(%{workspace_path: elsewhere}))

      refute String.starts_with?(path, elsewhere)
      assert String.starts_with?(path, root)
      assert String.contains?(path, "workspaces")
    end
  end

  describe "what the sandbox is provisioned with" do
    @tag subject: "Lagrange.Hosting.Provision/record-mechanism-both-receive-derived-path"
    test "the record and the mechanism both receive the derived path" do
      environment = environment()

      assert {:ok, record} = Provision.run(environment)

      expected = Provision.workspace_path(environment)

      assert record.workspace_path == expected
      assert RecordingMechanism.last_sandbox().workspace_path == expected
    end

    @tag subject: "Lagrange.Hosting.Provision/sandbox-host-storage-root-still-provisions"
    test "a sandbox on a host with no storage root still provisions" do
      with_config(:lagrange_storage, [{Filesystem, []}])

      assert {:ok, record} = Provision.run(environment())

      assert record.workspace_path == nil
      assert RecordingMechanism.last_sandbox().workspace_path == nil
    end
  end
end
