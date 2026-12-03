defmodule Lagrange.Hosting.Beam.WorkspaceMoveTest do
  @moduledoc """
  A workspace moves whole and verified while its sandbox is stopped, and a
  start during the move waits for it (`sandbox/FR-1561`).
  """
  use Lagrange.Platform.DataCase, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  require Ash.Query

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Links
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Beam.WorkspaceHome
  alias Lagrange.Hosting.Beam.WorkspaceHomes
  alias Lagrange.Hosting.Beam.WorkspaceMove
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Platform.TestSupport.Generators.Tenancy
  alias Lagrange.Storage.Backend.Gateway, as: Remote
  alias Lagrange.Storage.Backend.Local
  alias Lagrange.Storage.Backend.Service, as: WorkspaceService

  @mb 512
  @client ExSandbox.Mechanism.Gateway

  def socket(path), do: {:ok, path}

  defmodule Lossy do
    @moduledoc false
    alias Lagrange.Storage.Backend.Gateway, as: Remote

    def call(at, {:write_many, root, entries}),
      do:
        Remote.call(
          at,
          {:write_many, root, Enum.reject(entries, &(elem(&1, 0) == "lib/lost.ex"))}
        )

    def call(at, request), do: Remote.call(at, request)
  end

  setup %{tmp_dir: tmp_dir} do
    stack = Mechanism.install(:healthy, stack: :moving_workspace)

    with_config(:lagrange_hosting, [
      {Placements,
       mechanisms: [Mechanism, @client],
       pressure_limit: nil,
       launch_limit: nil,
       local_memory_mb: 3 * @mb,
       admission_wait_ms: 0}
    ])

    capture_log(fn -> :ok = Placements.register_local() end)
    platform = local_gateway()
    remote = remote_gateway()
    with_config(:lagrange_hosting, [{Links, routing: true, ready: [remote.id]}])

    homes =
      for {gateway, name} <- [{platform, "platform"}, {remote, "gw2"}], into: %{} do
        tenants = Path.join(tmp_dir, name)
        File.mkdir_p!(tenants)
        socket = Path.join(System.tmp_dir!(), "lgm-#{System.unique_integer([:positive])}.sock")
        start_supervised!({WorkspaceService, socket: socket, tenants_root: tenants}, id: name)
        on_exit(fn -> File.rm(socket) end)
        {gateway.id, {socket, tenants}}
      end

    endpoint = fn gateway, key ->
      {socket, tenants} = Map.fetch!(homes, gateway.id)
      {Remote, {__MODULE__, socket}, Path.join(tenants, key)}
    end

    {:ok, stack: stack, platform: platform, remote: remote, homes: homes, endpoint: endpoint}
  end

  describe "the copy" do
    @tag scenario: "sandbox/FR-1561/S1"
    test "is verified, then the home switches and the old copy stays", ctx do
      key = key()
      claim(key, ctx.platform)
      source = workspace(ctx, ctx.platform, key)
      before = manifest(source)

      assert {:ok, %WorkspaceHome{state: :home} = home} =
               WorkspaceMove.move(key, ctx.remote.id, endpoint: ctx.endpoint)

      assert home.gateway_id == ctx.remote.id
      target = root(ctx, ctx.remote, key)
      aside = "#{source}.moved-#{Date.utc_today()}"

      assert manifest(target) == before
      assert manifest(aside) == before
      refute File.exists?(source)
      assert mode(Path.join(target, "bin/run")) == 0o755
      assert mode(Path.join(target, "notes/read-only.txt")) == 0o444
      assert {:ok, "app.ex"} = File.read_link(Path.join(target, "current"))
      assert File.dir?(Path.join(target, "empty"))
      assert git_head(target) == git_head(aside)
    end

    @tag scenario: "sandbox/FR-1561/S1"
    test "first gives files a sandbox uid holds back to the gateway account", ctx do
      key = key()
      claim(key, ctx.platform)
      source = workspace(ctx, ctx.platform, key)
      before = manifest(source)
      held = Path.join(source, "lib/app.ex")
      mode = mode(held)
      File.chmod!(held, 0o000)
      test = self()

      reclaim = fn root ->
        File.chmod!(Path.join(root, "lib/app.ex"), mode)
        send(test, {:reclaimed, root})
        :ok
      end

      assert {:ok, %WorkspaceHome{state: :home}} =
               WorkspaceMove.move(key, ctx.remote.id, endpoint: ctx.endpoint, reclaim: reclaim)

      assert_received {:reclaimed, ^source}
      assert manifest(root(ctx, ctx.remote, key)) == before
    end

    @tag scenario: "sandbox/FR-1561/S2"
    test "with a file still unreadable fails naming it and keeps the old home", ctx do
      key = key()
      claim(key, ctx.platform)
      source = workspace(ctx, ctx.platform, key)
      File.chmod!(Path.join(source, "lib/app.ex"), 0o000)

      assert {:error, {:unreadable, "lib/app.ex", :eacces}} =
               WorkspaceMove.move(key, ctx.remote.id,
                 endpoint: ctx.endpoint,
                 reclaim: fn _root -> :ok end
               )

      assert WorkspaceHomes.home_row(key).gateway_id == ctx.platform.id
      assert File.dir?(source)
      refute File.exists?("#{source}.moved-#{Date.utc_today()}")
    end

    @tag scenario: "sandbox/FR-1561/S2"
    test "that loses a file keeps the old home and the old copy", ctx do
      key = key()
      claim(key, ctx.platform)
      source = workspace(ctx, ctx.platform, key)
      before = manifest(source)

      lossy = fn gateway, key ->
        {Remote, at, root} = ctx.endpoint.(gateway, key)
        if gateway.id == ctx.remote.id, do: {Lossy, at, root}, else: {Remote, at, root}
      end

      assert {:error, {:manifest_differs, :copy, missing: [lost], extra: []}} =
               WorkspaceMove.move(key, ctx.remote.id, endpoint: lossy)

      assert String.starts_with?(lost, "lib/lost.ex\t")
      assert %WorkspaceHome{state: :home, gateway_id: gateway_id} = WorkspaceHomes.home_row(key)
      assert gateway_id == ctx.platform.id
      assert manifest(source) == before
      refute File.exists?("#{source}.moved-#{Date.utc_today()}")
    end
  end

  describe "a workspace in use" do
    @tag scenario: "sandbox/FR-1561/S3"
    test "is refused while its sandbox starts or runs, and nothing is copied", ctx do
      record = starting(ctx)
      key = key(record)
      claim(key, ctx.platform)
      workspace(ctx, ctx.platform, key)

      assert {:error, {:busy, :sandbox_running}} =
               WorkspaceMove.move(key, ctx.remote.id, endpoint: ctx.endpoint)

      refute File.exists?(root(ctx, ctx.remote, key))
      assert %WorkspaceHome{state: :home} = WorkspaceHomes.home_row(key)
    end

    @tag scenario: "sandbox/FR-1561/S3"
    test "is refused while a placement of its sandbox is active", ctx do
      record = provisioned(ctx)
      key = key(record)
      claim(key, ctx.platform)
      workspace(ctx, ctx.platform, key)

      Ash.create!(
        Placement,
        %{
          sandbox_id: record.id,
          gateway_id: ctx.platform.id,
          node_name: "app@sandbox",
          cookie_ref: "peer:stdio",
          memory_mb: @mb
        },
        action: :place,
        authorize?: false
      )

      assert {:error, {:busy, _reason}} =
               WorkspaceMove.move(key, ctx.remote.id, endpoint: ctx.endpoint)

      refute File.exists?(root(ctx, ctx.remote, key))
      assert WorkspaceHomes.home_row(key).gateway_id == ctx.platform.id
    end
  end

  describe "a start during a move" do
    @tag scenario: "sandbox/FR-1561/S4"
    test "waits as starting, then starts at the new home once the move ends", ctx do
      record = starting(ctx)
      home = claim(key(record), ctx.platform)
      moving = Ash.update!(home, %{}, action: :begin_move, authorize?: false)

      assert {:error, :no_capacity} = Placements.place(@client, sandbox(record))
      assert state(record) == :starting
      refute placement(record)

      Ash.update!(moving, %{to_gateway_id: ctx.remote.id},
        action: :finish_move,
        authorize?: false
      )

      assert {:ok, _sandbox} = Placements.place(@client, sandbox(record))
      assert placement(record).gateway_id == ctx.remote.id
    end
  end

  defp key, do: "#{Tenancy.active_tenant().id}/workspaces/#{Ash.UUID.generate()}"
  defp key(record), do: "#{record.owner_ref}/workspaces/#{record.environment_ref}"

  defp root(ctx, gateway, key), do: Path.join(elem(Map.fetch!(ctx.homes, gateway.id), 1), key)

  defp workspace(ctx, gateway, key) do
    root = root(ctx, gateway, key)
    File.mkdir_p!(Path.join(root, "lib"))
    File.mkdir_p!(Path.join(root, "empty"))
    File.write!(Path.join(root, "lib/app.ex"), "defmodule App do\nend\n")
    File.write!(Path.join(root, "lib/lost.ex"), "defmodule Lost do\nend\n")
    File.write!(Path.join(root, "app.ex"), "app")
    File.ln_s!("app.ex", Path.join(root, "current"))
    File.mkdir_p!(Path.join(root, "bin"))
    File.write!(Path.join(root, "bin/run"), "#!/bin/sh\n")
    File.chmod!(Path.join(root, "bin/run"), 0o755)
    File.mkdir_p!(Path.join(root, "notes"))
    File.write!(Path.join(root, "notes/read-only.txt"), "keep")
    File.chmod!(Path.join(root, "notes/read-only.txt"), 0o444)
    git(root, ["init", "-q"])
    git(root, ["add", "-A"])
    git(root, ["-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-qm", "first"])
    root
  end

  defp git(root, args) do
    {_output, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
  end

  defp git_head(root) do
    {head, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: root, stderr_to_stdout: true)
    head
  end

  defp manifest(root) do
    {:ok, lines} = Local.call(nil, {:manifest, root})
    lines
  end

  defp mode(path), do: Bitwise.band(File.lstat!(path).mode, 0o7777)

  defp claim(key, gateway) do
    Ash.create!(WorkspaceHome, %{workspace: key, gateway_id: gateway.id},
      action: :claim,
      authorize?: false
    )
  end

  defp provisioned(ctx) do
    environment = environment()

    SandboxRecord
    |> Ash.Changeset.for_create(
      :provision,
      %{
        id: Ash.UUID.generate(),
        owner_ref: environment.owner_ref,
        environment_ref: environment.id,
        template_ref: "conformance-template",
        mechanism: ctx.stack,
        memory_limit_mb: @mb
      },
      authorize?: false
    )
    |> Ash.create!()
  end

  defp starting(ctx),
    do: ctx |> provisioned() |> Ash.update!(%{}, action: :mark_starting, authorize?: false)

  defp sandbox(record) do
    %ExSandbox.Sandbox{
      id: record.id,
      owner_ref: record.owner_ref,
      template_ref: "conformance-template",
      memory_limit_mb: @mb
    }
  end

  defp environment do
    tenant = Tenancy.active_tenant()

    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "site"},
        action: :create,
        authorize?: false
      )

    Ash.create!(
      Environment,
      %{
        project_id: project.id,
        name: "live",
        target_stack: :elixir,
        template_name: "elixir",
        purpose: :production
      },
      action: :create,
      authorize?: false
    )
  end

  defp local_gateway do
    Gateway
    |> Ash.Query.filter(is_nil(launch_target))
    |> Ash.read_one!(authorize?: false)
  end

  defp remote_gateway do
    Gateway
    |> Ash.Changeset.for_create(
      :register,
      %{
        node_name: "gw-#{System.unique_integer([:positive])}",
        launch_target: "acme-gw2@10.77.0.3",
        max_sandboxes: 10,
        memory_total_mb: 2 * @mb,
        hardening_available: true
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
    |> Ash.update!()
  end

  defp placement(record) do
    Placement
    |> Ash.Query.filter(sandbox_id == ^record.id and active == true)
    |> Ash.read_one!(authorize?: false)
  end

  defp state(record), do: Ash.get!(SandboxRecord, record.id, authorize?: false).state
end
