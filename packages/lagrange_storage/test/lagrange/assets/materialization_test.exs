defmodule Lagrange.Assets.MaterializationTest do
  @moduledoc """
  The agent half of `assets/FR-005` — the run gets files, and nothing else.

  ## ⚠️ The absence is graded, not assumed

  Two of the assertions here are about what is NOT in the run's directory: no
  credential and no URL. An absence proven by "we never wrote one" grades
  nothing, so they are written as a sweep over every file the materialisation
  actually produced, checking each against the configured store's own secret
  and endpoint. A future version that helpfully dropped a manifest with a
  presigned URL in it would fail these without anyone having to remember to
  update them.
  """
  use Lagrange.Platform.DataCase, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Assets
  alias Lagrange.Assets.Materialization
  alias Lagrange.Storage.Filesystem
  alias Lagrange.Platform.TestSupport.Generators

  @png <<0x89, "PNG\r\n", 0x1A, "\n", 0, 0, 0, 13, "IHDR">>
  @notes "# Notes\n\nBuild the thing.\n"

  # Distinctive enough that its appearance anywhere under the run's directory
  # is unambiguous, and shaped like the credential it stands in for.
  @secret "SECRET-MATERIALIZATION-4f2a"
  @endpoint "http://garage.invalid:9002"

  setup %{tmp_dir: tmp_dir} do
    root = Path.join(tmp_dir, "root")

    LagrangeTestKit.Config.with_config(:lagrange_storage, %{Filesystem => [root: root]})

    LagrangeTestKit.Config.with_config(:lagrange_storage, %{
      Lagrange.Storage.Objects => [
        endpoint: @endpoint,
        bucket: "axonn-assets",
        region: "us-east-1",
        access_key_id: "materialization-test",
        secret_access_key: @secret
      ]
    })

    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)

    project =
      Lagrange.Platform.TestSupport.Projects.project(
        owner_ref: tenant.id,
        name: "materialization"
      )

    %{
      root: root,
      tenant: tenant,
      scope: scope,
      project: project,
      store: start_store(),
      attribution: %{tenant_ref: tenant.id, run_ref: "run-#{System.unique_integer([:positive])}"}
    }
  end

  describe "directory/1" do
    @tag subject: "Lagrange.Storage.Filesystem/run-path-nothing-beside"
    test "is the run's own path and nothing beside it", ctx do
      assert {:ok, run_path} = Filesystem.run_path(ctx.attribution)
      assert {:ok, directory} = Materialization.directory(ctx.attribution)

      # Against the derivation rather than against a literal: a copy of the
      # layout here would keep passing after the layout moved.
      assert directory == Path.join(run_path, "assets")
      assert String.starts_with?(directory, Path.join(ctx.root, ctx.tenant.id))
    end

    @tag subject: "Lagrange.Storage.Filesystem/create-resolver-asked-run"
    test "does not create it -- a resolver is asked, not run", ctx do
      assert {:ok, directory} = Materialization.directory(ctx.attribution)
      refute File.exists?(directory)
    end

    # The refusals are `run_path/1`'s, unchanged. Passed through rather than
    # re-worded, so the field-naming discipline that module documents at length
    # is not re-implemented here to drift from it.
    @tag subject: "Lagrange.Storage.Filesystem/passes-path-refusals-through-name"
    test "passes the path refusals through by name", ctx do
      LagrangeTestKit.Config.without_config(:lagrange_storage, [Filesystem])
      assert {:error, :storage_root_not_configured} = Materialization.directory(ctx.attribution)

      LagrangeTestKit.Config.with_config(:lagrange_storage, %{Filesystem => [root: ctx.root]})

      assert {:error, {:unsafe_storage_segment, :run_ref}} =
               Materialization.directory(%{ctx.attribution | run_ref: "../../etc"})
    end
  end

  describe "materialize/3" do
    @tag subject: "Lagrange.Storage.Filesystem/writes-stored-asset-file-under"
    test "writes each stored asset as a file under the run's own directory", ctx do
      {:ok, image} = store(ctx, "photo.png", @png)
      {:ok, notes} = store(ctx, "notes.md", @notes)

      assert {:ok, paths} = materialize(ctx)
      assert {:ok, directory} = Materialization.directory(ctx.attribution)

      assert Enum.sort(paths) ==
               Enum.sort([
                 Path.join(directory, image.id <> ".png"),
                 Path.join(directory, notes.id <> ".txt")
               ])

      # ⚠️ The bytes, not the count. A materialisation that created empty files
      # of the right names passes a listing assertion and hands the agent
      # nothing.
      assert File.read!(Path.join(directory, image.id <> ".png")) == @png
      assert File.read!(Path.join(directory, notes.id <> ".txt")) == @notes
    end

    # `assets/FR-005/S2`, the half a happy-path test cannot see.
    @tag subject: "Lagrange.Storage.Filesystem/run-holds-credential-url-object"
    test "the run holds no credential and no URL for the object store", ctx do
      {:ok, _} = store(ctx, "photo.png", @png)
      {:ok, _} = store(ctx, "notes.md", @notes)

      assert {:ok, _paths} = materialize(ctx)
      {:ok, run_path} = Filesystem.run_path(ctx.attribution)

      # Every file under the RUN's path, not only the ones materialisation
      # returned -- a manifest written beside them is exactly what this is
      # looking for.
      written = Path.wildcard(Path.join(run_path, "**"), match_dot: true)
      contents = written |> Enum.filter(&File.regular?/1) |> Enum.map(&File.read!/1)

      refute Enum.any?(contents, &String.contains?(&1, @secret))
      refute Enum.any?(contents, &String.contains?(&1, @endpoint))
      refute Enum.any?(contents, &String.contains?(&1, "axonn-assets"))
      refute Enum.any?(contents, &(&1 =~ ~r/X-Amz-Signature|s3:\/\//))

      # And not in the names either.
      refute Enum.any?(written, &String.contains?(&1, "axonn-assets"))
    end

    # The uploader's filename is a value a person chose and this is a directory
    # an agent then walks. Derived, never carried across.
    @tag subject: "Lagrange.Storage.Filesystem/names-files-asset-derived-type"
    test "names files from the asset and the derived type, never from the upload", ctx do
      {:ok, asset} = store(ctx, "../../etc/passwd", @png)

      assert {:ok, [path]} = materialize(ctx)
      assert Path.basename(path) == asset.id <> ".png"
      refute String.contains?(path, "passwd")
      assert Path.dirname(path) == elem(Materialization.directory(ctx.attribution), 1)
    end

    # A reserved row's object may not exist, and an agent
    # handed an empty file where notes were meant to be cannot tell.
    @tag subject: "Lagrange.Storage.Filesystem/reserved-asset-materialised"
    test "a reserved asset is not materialised", ctx do
      {:ok, stored} = store(ctx, "notes.md", @notes)

      _reserved =
        Assets.reserve_asset!(
          "pending.png",
          "image/png",
          %{tenant_id: ctx.tenant.id, project_id: ctx.project.id},
          scope: ctx.scope
        )

      assert {:ok, [path]} = materialize(ctx)
      assert Path.basename(path) == stored.id <> ".txt"
    end

    # Entitlement is the policy read, so this needs no filter of its own -- and
    # that is the assertion: another tenant's asset in the same store is not
    # reachable by naming this run.
    @tag subject: "Lagrange.Storage.Filesystem/project-assets-written"
    test "only the project's own assets are written", ctx do
      {:ok, mine} = store(ctx, "notes.md", @notes)

      other = Generators.Tenancy.active_tenant()
      other_scope = scope_for(other.id)

      other_project =
        Lagrange.Platform.TestSupport.Projects.project(owner_ref: other.id, name: "theirs")

      {:ok, theirs} =
        Assets.store_upload(other_project.id, "theirs.md", "# Theirs\n",
          scope: other_scope,
          transport: ctx.store.transport
        )

      assert {:ok, [path]} = materialize(ctx)
      assert Path.basename(path) == mine.id <> ".txt"
      refute String.contains?(path, theirs.id)
    end

    # ⚠️ Halts rather than writing the rest. A run prepared with SOME of its
    # assets produces output that silently reflects a subset, and nothing
    # downstream can tell that from the whole.
    @tag subject: "Lagrange.Storage.Filesystem/reports-fetch-failure-rather-preparing"
    test "reports a fetch failure rather than preparing a partial run", ctx do
      {:ok, _} = store(ctx, "notes.md", @notes)

      assert {:error, {:object_store_refused, 500}} =
               Materialization.materialize(ctx.attribution, ctx.project.id,
                 scope: ctx.scope,
                 transport: fn _request -> {:ok, %{status: 500, headers: %{}, body: ""}} end
               )
    end

    @tag subject: "assets/FR-024/S1"
    test "an asset past the buffered limit reaches the directory without being buffered", ctx do
      {:ok, asset} = store(ctx, "reel.png", @png)
      size = 100 * 1024 * 1024
      asset = Ash.Seed.update!(asset, %{byte_size: size})
      over_get_limit = Lagrange.Storage.Objects.max_bytes()
      assert size > over_get_limit

      Agent.update(ctx.store.pid, &Map.put(&1, asset.key, {:sized, size}))

      materializing = Task.async(fn -> materialize(ctx) end)
      peak = peak_held(materializing.pid, 0)

      assert {:ok, [path]} = Task.await(materializing, 60_000)
      assert File.stat!(path).size == size
      assert peak < 16 * 1024 * 1024
      refute File.exists?(path <> ".part")
    end

    @tag subject: "assets/FR-024/S2"
    test "an asset already in the directory is not downloaded again", ctx do
      {:ok, _} = store(ctx, "photo.png", @png)
      {:ok, _} = store(ctx, "notes.md", @notes)

      assert {:ok, first} = materialize(ctx)
      fetched = fetches(ctx)
      assert fetched == 2

      assert {:ok, second} = materialize(ctx)
      assert Enum.sort(second) == Enum.sort(first)
      assert fetches(ctx) == fetched
    end

    @tag subject: "assets/FR-024/a-short-file-is-fetched-again"
    test "a file short of the asset's size is fetched again", ctx do
      {:ok, _} = store(ctx, "notes.md", @notes)

      assert {:ok, [path]} = materialize(ctx)
      File.write!(path, "# No")

      assert {:ok, [^path]} = materialize(ctx)
      assert File.read!(path) == @notes
      assert fetches(ctx) == 2
    end

    @tag subject: "assets/FR-024/a-broken-stream-leaves-no-file"
    test "a stream that breaks leaves no file behind", ctx do
      {:ok, _} = store(ctx, "notes.md", @notes)

      assert {:error, {:object_store_refused, 500}} =
               Materialization.materialize(ctx.attribution, ctx.project.id,
                 scope: ctx.scope,
                 transport: fn %{into: into} ->
                   Enum.into(["# No"], into)
                   {:ok, %{status: 500, headers: %{}, body: ""}}
                 end
               )

      {:ok, directory} = Materialization.directory(ctx.attribution)
      assert File.ls!(directory) == []
    end

    @tag subject: "Lagrange.Storage.Filesystem/unconfigured-root-refuses-before-anything"
    test "an unconfigured root refuses before anything is written", ctx do
      {:ok, _} = store(ctx, "notes.md", @notes)
      LagrangeTestKit.Config.without_config(:lagrange_storage, [Filesystem])
      assert {:error, :storage_root_not_configured} = materialize(ctx)
      refute File.exists?(ctx.root)
    end
  end

  defp materialize(ctx) do
    Materialization.materialize(ctx.attribution, ctx.project.id,
      scope: ctx.scope,
      transport: ctx.store.transport
    )
  end

  defp fetches(ctx), do: Agent.get(ctx.store.pid, &Map.get(&1, :fetches, 0))

  # The most the process held at once: its own heap and the binaries it refers to.
  defp peak_held(pid, peak) do
    case Process.info(pid, [:total_heap_size, :binary]) do
      nil ->
        peak

      [total_heap_size: words, binary: binaries] ->
        held = words * :erlang.system_info(:wordsize) + Enum.sum_by(binaries, &elem(&1, 1))
        peak_held(pid, max(peak, held))
    end
  end

  defp store(ctx, filename, bytes) do
    Assets.store_upload(ctx.project.id, filename, bytes,
      scope: ctx.scope,
      transport: ctx.store.transport
    )
  end

  defp start_store do
    {:ok, pid} = Agent.start_link(fn -> %{} end)
    %{pid: pid, transport: fn request -> handle(pid, request) end}
  end

  defp handle(pid, %{method: :put, key: key, body: body, headers: headers}) do
    content_type =
      Enum.find_value(headers, fn {name, value} -> if name == "content-type", do: value end)

    Agent.update(pid, &Map.put(&1, key, %{body: body, content_type: content_type}))
    {:ok, %{status: 200, headers: %{}, body: ""}}
  end

  defp handle(pid, %{method: :get, key: key, into: into}) do
    Agent.update(pid, &Map.update(&1, :fetches, 1, fn n -> n + 1 end))

    case Agent.get(pid, & &1[key]) do
      nil ->
        {:ok, %{status: 404, headers: %{}, body: ""}}

      {:sized, size} ->
        chunk = :binary.copy(<<0>>, 1024 * 1024)
        {:ok, %{status: 200, headers: %{}, body: Enum.into(chunks(chunk, size), into)}}

      %{body: body, content_type: content_type} ->
        {:ok,
         %{status: 200, headers: %{"content-type" => [content_type]}, body: read(body, into)}}
    end
  end

  defp handle(pid, %{method: :delete, key: key}) do
    Agent.update(pid, &Map.delete(&1, key))
    {:ok, %{status: 204, headers: %{}, body: ""}}
  end

  defp read(body, nil), do: body
  defp read(body, into), do: Enum.into([body], into)

  defp chunks(chunk, size), do: Stream.duplicate(chunk, div(size, byte_size(chunk)))
end
