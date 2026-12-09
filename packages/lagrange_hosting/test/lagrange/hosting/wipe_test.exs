defmodule Lagrange.Hosting.WipeTest do
  @moduledoc "Wiping a host's tenant work (`hosting/FR-1960`, `hosting/FR-1961`)."
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.WorkspaceHome
  alias Lagrange.Hosting.StoreSnapshot
  alias Lagrange.Hosting.Wipe
  alias Lagrange.Storage.Filesystem

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Port do
    def wipe_tenant_work(opts) do
      send(self(), {:wiped, opts})

      [
        Wipe.sweep(:projects, ["p1", "p2"], & &1, fn _ -> :ok end, opts[:yes]),
        Wipe.sweep(:sites, ["s1"], & &1, fn _ -> :ok end, opts[:yes])
      ]
    end
  end

  defmodule SilentPort do
    def workspace(_tenant, _environment), do: {:ok, "/"}
  end

  setup %{tmp_dir: root} do
    storage = Path.join(root, "tenants")
    snapshots = Path.join(root, "snapshots")
    with_config(:lagrange_storage, [{Filesystem, root: storage}])
    with_config(:lagrange_hosting, [{StoreSnapshot, root: snapshots}])
    %{storage: storage, snapshots: snapshots}
  end

  defp workspace(storage, home?) do
    key = Path.join([Ecto.UUID.generate(), "workspaces", Ecto.UUID.generate()])
    File.mkdir_p!(Path.join([storage, key, "lib"]))
    File.write!(Path.join([storage, key, "lib", "app.ex"]), "defmodule App, do: nil")

    if home? do
      gateway =
        Gateway
        |> Ash.Changeset.for_create(
          :register,
          %{
            node_name: "gw-#{System.unique_integer([:positive])}",
            launch_target: nil,
            max_sandboxes: 10,
            memory_total_mb: 4096,
            hardening_available: true
          },
          authorize?: false
        )
        |> Ash.create!()

      WorkspaceHome
      |> Ash.Changeset.for_create(:claim, %{workspace: key, gateway_id: gateway.id},
        authorize?: false
      )
      |> Ash.create!()
    end

    key
  end

  defp snapshot(snapshots) do
    row =
      StoreSnapshot
      |> Ash.Changeset.for_create(
        :begin,
        %{
          environment_ref: Ecto.UUID.generate(),
          sandbox_ref: Ecto.UUID.generate(),
          store: "store_#{System.unique_integer([:positive])}",
          reason: :manual
        },
        authorize?: false
      )
      |> Ash.create!()

    path = Path.join([snapshots, row.environment_ref, row.id <> ".dump"])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "dump")

    row
    |> Ash.Changeset.for_update(
      :complete,
      %{path: path, size_bytes: 4, sha256: "x", tools: "pg_dump"},
      authorize?: false
    )
    |> Ash.update!()
  end

  defp counts(reports), do: Map.new(reports, &{&1.kind, {&1.found, &1.removed}})

  defp homes, do: Ash.read!(WorkspaceHome, authorize?: false)

  defp snapshot_state(row), do: Ash.get!(StoreSnapshot, row.id, authorize?: false).state

  @tag scenario: "hosting/FR-1960/S1"
  test "a dry run counts every kind and changes nothing", ctx do
    homed = workspace(ctx.storage, true)
    bare = workspace(ctx.storage, false)
    row = snapshot(ctx.snapshots)

    reports = Wipe.run(product: nil)

    assert counts(reports) == %{sandboxes: {0, 0}, workspaces: {2, 0}, store_snapshots: {1, 0}}
    assert File.dir?(Path.join(ctx.storage, homed))
    assert File.dir?(Path.join(ctx.storage, bare))
    assert [%{workspace: ^homed}] = homes()
    assert snapshot_state(row) == :completed
    assert File.exists?(row.path)
  end

  @tag scenario: "hosting/FR-1960/S2"
  test "with yes every workspace and snapshot goes through its destroy path, and a rerun finds none",
       ctx do
    homed = workspace(ctx.storage, true)
    bare = workspace(ctx.storage, false)
    row = snapshot(ctx.snapshots)

    reports = Wipe.run(product: nil, yes: true)

    assert counts(reports) == %{sandboxes: {0, 0}, workspaces: {2, 2}, store_snapshots: {1, 1}}
    assert Enum.all?(reports, &(&1.failures == []))
    refute File.exists?(Path.join(ctx.storage, homed))
    refute File.exists?(Path.join(ctx.storage, bare))
    assert homes() == []
    assert snapshot_state(row) == :reaped
    refute File.exists?(row.path)

    assert counts(Wipe.run(product: nil, yes: true)) ==
             %{sandboxes: {0, 0}, workspaces: {0, 0}, store_snapshots: {0, 0}}
  end

  @tag scenario: "hosting/FR-1960/S3"
  test "a failed item is logged with its id and reason and the rest are removed" do
    remove = fn
      "b" -> {:error, :busy}
      "c" -> raise "gone wrong"
      _ -> :ok
    end

    kinds = [
      {:sandboxes, fn -> {:ok, ["a", "b", "c", "d"]} end, & &1, remove},
      {:workspaces, fn -> {:error, :unreachable} end, & &1, remove}
    ]

    log =
      capture_log(fn ->
        assert [sandboxes, workspaces] = Wipe.run(product: nil, kinds: kinds, yes: true)
        send(self(), {:reports, sandboxes, workspaces})
      end)

    assert_received {:reports, sandboxes, workspaces}
    assert %{found: 4, removed: 2, failures: [{"b", :busy}, {"c", "gone wrong"}]} = sandboxes
    assert %{found: 0, removed: 0, failures: [{:listing, :unreachable}]} = workspaces
    assert log =~ ~s(sandboxes "b" not removed: :busy)
    assert log =~ ~s(sandboxes "c" not removed)
    assert log =~ "workspaces not listed: :unreachable"
  end

  @tag scenario: "hosting/FR-1961/S1"
  test "the product's port reports its projects and sites first, under the same yes" do
    assert [%{kind: :projects, found: 2, removed: 0}, %{kind: :sites, found: 1, removed: 0}] =
             Wipe.run(product: Port, kinds: [])

    assert_received {:wiped, [yes: false]}

    assert [%{kind: :projects, removed: 2}, %{kind: :sites, removed: 1}] =
             Wipe.run(product: Port, kinds: [], yes: true)

    assert_received {:wiped, [yes: true]}
    assert Wipe.run(product: SilentPort, kinds: []) == []
  end

  test "the task evaluates the wipe on the host, a dry run unless --yes" do
    assert Mix.Tasks.Lagrange.Hosting.Wipe.code(false) == "Lagrange.Hosting.Wipe.main(yes: false)"
    assert Mix.Tasks.Lagrange.Hosting.Wipe.code(true) == "Lagrange.Hosting.Wipe.main(yes: true)"
  end
end
