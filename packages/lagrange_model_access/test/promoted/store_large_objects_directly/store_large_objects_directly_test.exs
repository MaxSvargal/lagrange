defmodule Lagrange.Promoted.StoreLargeObjectsDirectly.DirectUploadTest do
  @moduledoc """
  Promoted out of `store-large-objects-directly`; graded here:
  `assets/FR-016`, `assets/FR-017`: a browser's upload goes straight to the dev
  Garage under the reserved key only, and becomes an asset only once confirmed.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Assets
  alias Lagrange.Storage.Objects
  alias Lagrange.Engine.Test.Generators

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_storage, [
      {Lagrange.Storage.Objects,
       Keyword.put(Lagrange.Storage.Objects.config(), :ceilings,
         asset: 5_000_000_000,
         artifact: 5_000_000_000,
         transcript: 25_000_000,
         run_archive: 2_000_000_000
       )}
    ])
  end

  @moduletag given: [:tenant, :scope]
  setup %{tenant: tenant} do
    %{project: Generators.project(owner_ref: tenant.id, name: "direct-upload")}
  end

  defp start(ctx, filename, size, opts \\ []) do
    result = Assets.start_upload(ctx.project.id, filename, size, [scope: ctx.scope] ++ opts)

    with {:ok, %{asset: asset}} <- result do
      on_exit(fn ->
        Objects.abort_multipart(asset.key, asset.upload_id)
        Objects.delete(asset.key)
      end)
    end

    result
  end

  defp put(url, body), do: Req.put!(url, body: body, retry: false, decode_body: false)

  defp with_path(url, fun) do
    uri = URI.parse(url)
    URI.to_string(%{uri | path: fun.(uri.path)})
  end

  defp with_query(url, name, value) do
    uri = URI.parse(url)

    query =
      uri.query
      |> URI.decode_query()
      |> Map.put(name, value)
      |> URI.encode_query(:rfc3986)

    URI.to_string(%{uri | query: query})
  end

  describe "assets/FR-016/S1" do
    @describetag subject: "assets/FR-016/S1"

    test "a part URL writes its own part and is refused for any other key or part", ctx do
      {:ok, %{asset: asset, parts: [%{part: 1, url: url}]}} = start(ctx, "film.bin", 3)
      {:ok, other} = start(ctx, "other.bin", 3)

      other_path = fn path -> String.replace(path, asset.key, other.asset.key) end

      assert put(with_path(url, other_path), "abc").status == 403,
             "a part URL wrote under another reserved key"

      assert put(with_path(url, &(&1 <> "x")), "abc").status == 403,
             "a part URL wrote under a key it was not signed for"

      assert put(with_query(url, "partNumber", "2"), "abc").status == 403,
             "a part URL wrote a part it was not signed for"

      assert put(url, "abc").status == 200
      assert {:ok, [%{number: 1, size: 3}]} = Objects.list_parts(asset.key, asset.upload_id)
      assert {:ok, []} = Objects.list_parts(other.asset.key, other.asset.upload_id)
    end

    @tag subject: "assets/FR-016/S1/expired-part-url-refused-renewed-one"
    test "an expired part URL is refused and a renewed one writes the part", ctx do
      an_hour_ago = DateTime.add(DateTime.utc_now(), -3600)

      {:ok, %{asset: asset, parts: [%{url: stale}]}} =
        start(ctx, "film.bin", 3, now: an_hour_ago)

      assert put(stale, "abc").status in 400..403, "an expired part URL still wrote"

      {:ok, [%{part: 1, url: fresh}]} = Assets.upload_part_urls(asset, [1])
      assert put(fresh, "abc").status == 200
    end

    @tag subject: "assets/FR-016/S1/declared-size-over-asset-ceiling-refused"
    test "a declared size over the asset ceiling is refused before anything is presigned",
         ctx do
      over = Objects.ceiling(:asset) + 1

      assert {:error, {:object_too_large, _} = reason} = start(ctx, "huge.bin", over)
      assert Exception.message(Lagrange.Assets.UploadRefused.exception(reason: reason)) =~ "5 GB"
      assert {:ok, []} = Assets.list_assets(scope: ctx.scope)
    end
  end

  describe "assets/FR-016/S2" do
    @describetag subject: "assets/FR-016/S2"

    test "an uploaded asset is absent until confirmed, then holds what the store read", ctx do
      first = :binary.copy(<<0x89, "PNG\r\n", 0x1A, "\n">> <> :rand.bytes(56), 87_382)
      last = :rand.bytes(1234)
      bytes = first <> last

      {:ok, %{asset: asset, parts: urls}} =
        start(ctx, "photo.png", byte_size(bytes), parts: [1, 2])

      [%{part: 1, url: one}, %{part: 2, url: two}] = urls
      assert put(one, first).status == 200
      assert put(two, last).status == 200

      assert {:ok, []} = Assets.list_assets_for_project(ctx.project.id, scope: ctx.scope),
             "an asset whose upload was not confirmed is listed"

      assert {:ok, stored} = Assets.confirm_upload(asset, scope: ctx.scope)

      assert %{state: :stored, media_type: "image/png", upload_id: nil} = stored
      assert stored.byte_size == byte_size(bytes)
      assert stored.checksum == Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
      assert {:ok, [listed]} = Assets.list_assets_for_project(ctx.project.id, scope: ctx.scope)
      assert listed.id == asset.id
    end

    @tag subject: "assets/FR-016/S2/refused-type-deletes-object-names-reason"
    test "a refused type deletes the object and names the reason", ctx do
      svg = ~s{<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>}
      {:ok, %{asset: asset, parts: [%{url: url}]}} = start(ctx, "logo.png", byte_size(svg))
      assert put(url, svg).status == 200

      assert {:error, error} = Assets.confirm_upload(asset, scope: ctx.scope)
      assert Exception.message(error) =~ "SVG files are not accepted"
      assert {:error, :object_not_found} = Objects.head(asset.key)
      assert {:ok, []} = Assets.list_assets_for_project(ctx.project.id, scope: ctx.scope)
    end

    @tag subject: "assets/FR-016/S2/stored-size-other-than-declared-one"
    test "a stored size other than the declared one is refused, naming both", ctx do
      {:ok, %{asset: asset, parts: [%{url: url}]}} = start(ctx, "notes.txt", 10)
      assert put(url, "abc").status == 200

      assert {:error, error} = Assets.confirm_upload(asset, scope: ctx.scope)
      assert Exception.message(error) =~ "3 bytes, not the 10"
      assert {:ok, []} = Assets.list_assets_for_project(ctx.project.id, scope: ctx.scope)
    end

    @tag subject: "assets/FR-016/S2/text-file-typed-from-leading-bytes"
    test "a text file is typed from its leading bytes even when a character spans the cut",
         ctx do
      text = String.duplicate("a", 4095) <> "é" <> String.duplicate("b", 100)
      {:ok, %{asset: asset, parts: [%{url: url}]}} = start(ctx, "notes.md", byte_size(text))
      assert put(url, text).status == 200

      assert {:ok, %{media_type: "text/plain"}} = Assets.confirm_upload(asset, scope: ctx.scope)
    end
  end

  describe "assets/FR-017/S1" do
    @describetag subject: "assets/FR-017/S1"

    defp age(asset, days) do
      Ash.Seed.update!(asset, %{inserted_at: DateTime.add(DateTime.utc_now(), -days, :day)},
        tenant: asset.tenant_id
      )
    end

    defp sweep do
      Oban.Testing.perform_job(Lagrange.Assets.Asset.AshOban.ActionWorker.Sweep, %{},
        repo: Lagrange.Platform.TestRepo
      )
    end

    defp listed(ctx) do
      {:ok, assets} = Assets.list_assets(scope: ctx.scope)
      assets |> Enum.map(& &1.id) |> MapSet.new()
    end

    test "the sweep discards an upload left reserved for seven days, with its object", ctx do
      {:ok, %{asset: parted, parts: [%{url: url}]}} = start(ctx, "film.bin", 3)
      assert put(url, "abc").status == 200

      {:ok, %{asset: written}} = start(ctx, "photo.bin", 3)
      :ok = Objects.put(written.key, "abc", "application/octet-stream")

      {:ok, %{asset: fresh, parts: [%{url: fresh_url}]}} = start(ctx, "fresh.bin", 3)
      assert put(fresh_url, "abc").status == 200

      {:ok, stored} = Assets.store_upload(ctx.project.id, "kept.txt", "kept", scope: ctx.scope)
      on_exit(fn -> Objects.delete(stored.key) end)

      age(parted, 8)
      age(written, 8)
      age(fresh, 6)
      age(stored, 30)

      assert :ok = sweep()

      assert listed(ctx) == MapSet.new([fresh.id, stored.id])
      assert {:ok, []} = Objects.list_parts(parted.key, parted.upload_id) |> absent_upload()
      assert {:error, :object_not_found} = Objects.head(written.key)
      assert {:ok, [%{number: 1}]} = Objects.list_parts(fresh.key, fresh.upload_id)
      assert {:ok, %{byte_size: 4}} = Objects.head(stored.key)
    end
  end

  defp absent_upload({:error, _}), do: {:ok, []}
  defp absent_upload(listed), do: listed
end

defmodule Lagrange.Promoted.StoreLargeObjectsDirectly.EngineStreamTest do
  @moduledoc """
  Promoted out of `store-large-objects-directly`; graded here:
  `assets/FR-015`: the engine's `:object` artifacts and run archives stream
  through the platform store, and archives written whole before stay readable.
  """
  use ExUnit.Case, async: true

  @moduletag slow: "streams 200 MiB through the object store"

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_storage, [
      {Lagrange.Storage.Objects,
       Keyword.put(Lagrange.Storage.Objects.config(), :ceilings,
         asset: 5_000_000_000,
         artifact: 5_000_000_000,
         transcript: 25_000_000,
         run_archive: 2_000_000_000
       )}
    ])
  end

  alias Lagrange.Engine.Artifact
  alias Lagrange.Engine.Artifacts
  alias Lagrange.Engine.RunArchive
  alias Lagrange.Storage.Objects

  @size 200 * 1024 * 1024
  @chunk 1024 * 1024
  @heap_bound 100 * 1024 * 1024

  setup do
    tenant_id = Ecto.UUID.generate()
    on_exit(fn -> Objects.delete_prefix(tenant_id) end)
    %{tenant_id: tenant_id}
  end

  defp bound_store,
    do: Lagrange.Engine.Test.bind(Lagrange.Engine.Store, Lagrange.Platform.Ports.Store)

  defp fixture(path) do
    File.open!(path, [:write, :binary], fn file ->
      :rand.seed(:exsss, {7, 7, 7})
      for _ <- 1..div(@size, @chunk), do: IO.binwrite(file, :rand.bytes(@chunk))
    end)
  end

  defp digest(path) do
    path
    |> File.stream!(@chunk)
    |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  defp bounded(fun) do
    words = div(@heap_bound, :erlang.system_info(:wordsize))
    parent = self()

    {pid, ref} =
      :erlang.spawn_opt(
        fn ->
          Process.put(:"$callers", [parent])
          send(parent, {:result, self(), fun.()})
        end,
        [
          :monitor,
          {:max_heap_size,
           %{size: words, kill: true, error_logger: false, include_shared_binaries: true}}
        ]
      )

    receive do
      {:result, ^pid, result} ->
        assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
        result

      {:DOWN, ^ref, :process, ^pid, reason} ->
        flunk("the transfer left its memory bound: #{inspect(reason)}")
    end
  end

  describe "assets/FR-015/S1/engine-artifacts-and-archives" do
    @describetag subject: "assets/FR-015/S1/engine-artifacts-and-archives"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @describetag timeout: 600_000

    test "a 200 MB artifact round-trips through the store in bounded memory",
         %{tenant_id: tenant_id, tmp_dir: tmp_dir} do
      source = Path.join(tmp_dir, "fixture.bin")
      copy = Path.join(tmp_dir, "copy.bin")
      fixture(source)

      assert {:ok, %{storage: :object, ref: ref, byte_size: @size, digest: digest}, _id} =
               bounded(fn ->
                 bound_store()

                 Artifacts.put_object(
                   %{tenant_id: tenant_id},
                   {"video/mp4", File.stream!(source, @chunk)}
                 )
               end)

      assert digest == digest(source)
      assert {:ok, %{byte_size: @size, content_type: "video/mp4"}} = Objects.head(ref)

      artifact = %Artifact{storage: :object, ref: ref}

      assert {:ok, _file} =
               bounded(fn ->
                 bound_store()
                 Artifacts.stream_object(artifact, File.stream!(copy))
               end)

      assert digest(copy) == digest
    end

    @tag subject:
           "assets/FR-015/S1/engine-artifacts-and-archives/bytes-still-record-object-digest-size"
    test "bytes still record as an object, digest and size alike", %{tenant_id: tenant_id} do
      bound_store()
      bytes = <<0, 255>> <> "an artifact"

      assert {:ok,
              %{ref: ref, byte_size: 13, digest: digest, media_type: "application/octet-stream"},
              _id} =
               Artifacts.put_object(%{tenant_id: tenant_id}, bytes)

      assert digest == Lagrange.Checksum.sha256(bytes)
      assert {:ok, %{body: ^bytes}} = Objects.get(ref)
    end

    @tag subject:
           "assets/FR-015/S1/engine-artifacts-and-archives/archive-written-whole-before-streaming-reads"
    test "an archive written whole before streaming reads back", %{tenant_id: tenant_id} do
      bound_store()
      run_id = Ecto.UUID.generate()
      {:ok, key} = Objects.run_archive_key(tenant_id, run_id)
      at = "2026-10-01T12:00:00.000000Z"

      rows =
        for seq <- 1..3 do
          %{
            id: Ecto.UUID.generate(),
            seq: seq,
            kind: "model_output",
            stage_id: nil,
            payload: %{"text" => "line #{seq}"},
            occurred_at: at,
            inserted_at: at
          }
        end

      body = rows |> Enum.map(&[Jason.encode_to_iodata!(&1), ?\n]) |> :zlib.gzip()
      assert :ok = Objects.put(key, body, "application/gzip")

      assert {:ok, events} = RunArchive.read(%{tenant_id: tenant_id, id: run_id})
      assert Enum.map(events, & &1.seq) == [1, 2, 3]
      assert Enum.map(events, & &1.payload["text"]) == ["line 1", "line 2", "line 3"]
      assert Enum.all?(events, &(&1.kind == :model_output and &1.run_id == run_id))
    end

    @tag subject:
           "assets/FR-015/S1/engine-artifacts-and-archives/truncated-archive-refused-not-read-short"
    test "a truncated archive is refused, not read short", %{tenant_id: tenant_id} do
      bound_store()
      run_id = Ecto.UUID.generate()
      {:ok, key} = Objects.run_archive_key(tenant_id, run_id)
      body = :zlib.gzip(String.duplicate(~s|{"seq":1}\n|, 1_000))

      assert :ok =
               Objects.put(key, binary_part(body, 0, div(byte_size(body), 2)), "application/gzip")

      assert {:error, {:archive_unreadable, _}} =
               RunArchive.read(%{tenant_id: tenant_id, id: run_id})
    end
  end
end

defmodule Lagrange.Promoted.StoreLargeObjectsDirectly.ObjectsStreamTest do
  @moduledoc """
  Promoted out of `store-large-objects-directly`; graded here:
  `assets/FR-015`: an object streams through the dev Garage in bounded memory,
  and a size over its kind's ceiling is refused before any request.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Storage.Objects

  @part 5 * 1024 * 1024
  @chunk 64 * 1024
  @heap_bound 3 * @part + 8 * 1024 * 1024

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_storage, [
      {Lagrange.Storage.Objects,
       Keyword.put(Lagrange.Storage.Objects.config(), :ceilings,
         asset: 5_000_000_000,
         artifact: 5_000_000_000,
         transcript: 25_000_000,
         run_archive: 2_000_000_000
       )}
    ])
  end

  defp key, do: "#{Ecto.UUID.generate()}/assets/#{Ecto.UUID.generate()}"

  defp source(seed, size) do
    Stream.resource(
      fn ->
        :rand.seed(:exsss, {seed, seed, seed})
        size
      end,
      fn
        0 ->
          {:halt, 0}

        left ->
          n = min(left, @chunk)
          {[:rand.bytes(n)], left - n}
      end,
      fn _ -> :ok end
    )
  end

  defp digest(enumerable) do
    enumerable
    |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
    |> :crypto.hash_final()
  end

  defp bounded(fun) do
    words = div(@heap_bound, :erlang.system_info(:wordsize))
    parent = self()

    {pid, ref} =
      :erlang.spawn_opt(
        fn ->
          Process.put(:"$callers", [parent])
          send(parent, {:result, self(), fun.()})
        end,
        [
          :monitor,
          {:max_heap_size,
           %{size: words, kill: true, error_logger: false, include_shared_binaries: true}}
        ]
      )

    receive do
      {:result, ^pid, result} ->
        assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
        result

      {:DOWN, ^ref, :process, ^pid, reason} ->
        flunk("the transfer left its memory bound: #{inspect(reason)}")
    end
  end

  describe "assets/FR-015/S1" do
    @describetag subject: "assets/FR-015/S1"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @describetag timeout: 300_000

    test "read-back equals written at every size, in memory independent of the size",
         %{tmp_dir: tmp_dir} do
      sizes = [0, 1, @part - 1, @part, @part + 1, 3 * @part + :rand.uniform(@part)]

      for {size, seed} <- Enum.with_index(sizes, 1) do
        key = key()
        on_exit(fn -> Objects.delete(key) end)

        assert :ok =
                 bounded(fn ->
                   Objects.put_stream(key, source(seed, size), "application/octet-stream",
                     part_size: @part,
                     max_bytes: 4 * @part + 1
                   )
                 end)

        assert {:ok, %{byte_size: ^size, etag: etag}} = Objects.head(key)

        if size > @part,
          do: assert(etag =~ ~r/-#{div(size - 1, @part) + 1}"?$/),
          else: refute(etag =~ ~r/-\d+"?$/)

        path = Path.join(tmp_dir, "read-#{seed}")

        assert {:ok, _file} = bounded(fn -> Objects.stream_to(key, File.stream!(path)) end)

        assert File.stat!(path).size == size
        assert digest(File.stream!(path, 1024 * 1024)) == digest(source(seed, size))
      end
    end

    @tag subject: "assets/FR-015/S1/range-read-returns-exactly-requested-bytes"
    test "a range read returns exactly the requested bytes" do
      key = key()
      on_exit(fn -> Objects.delete(key) end)
      bytes = :binary.list_to_bin(Enum.map(0..9_999, &rem(&1, 251)))

      assert :ok = Objects.put_stream(key, [bytes], "application/octet-stream")

      assert {:ok, %{body: body}} = Objects.get_range(key, 4_000..4_099)
      assert body == binary_part(bytes, 4_000, 100)
      assert {:error, :range_not_satisfiable} = Objects.get_range(key, 20_000..20_099)
    end
  end

  describe "assets/FR-015/S2" do
    @describetag subject: "assets/FR-015/S2"

    test "a declared size over the kind's ceiling is refused before any request, naming it" do
      never = fn _request -> flunk("reached the store with an object over its ceiling") end
      limit = Objects.ceiling(:asset)

      assert {:error, {:object_too_large, ^limit}} = Objects.admit(:asset, limit + 1)
      assert :ok = Objects.admit(:asset, limit)

      assert {:error, {:object_too_large, ^limit}} =
               Objects.put_stream(key(), [], "video/mp4",
                 kind: :asset,
                 size: limit + 1,
                 transport: never
               )
    end

    @tag subject: "assets/FR-015/S2/each-kind-reads-own-ceiling-from"
    test "each kind reads its own ceiling from configuration" do
      ceilings = Keyword.fetch!(Objects.config(), :ceilings)

      for kind <- [:asset, :artifact, :transcript, :run_archive] do
        assert Objects.ceiling(kind) == Keyword.fetch!(ceilings, kind)
      end
    end

    @tag subject: "assets/FR-015/S2/stream-that-outgrows-ceiling-aborted-not"
    test "a stream that outgrows its ceiling is aborted, not stored" do
      key = key()

      assert {:error, {:object_too_large, 10}} =
               Objects.put_stream(key, ["12345", "67890", "1"], "text/plain", max_bytes: 10)

      assert {:error, :object_not_found} = Objects.head(key)
    end
  end
end

defmodule Lagrange.Promoted.StoreLargeObjectsDirectly.ProviderUrlTest do
  @moduledoc """
  Promoted out of `store-large-objects-directly`; graded here:
  `assets/FR-005/S4`: a provider reads a step's declared inputs by presigned
  GETs against the dev Garage, one per input, each refused 15 minutes after
  it was issued.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Assets
  alias Lagrange.ModelAccess.ProviderInputs
  alias Lagrange.Storage.Objects
  alias Lagrange.Engine.Test.Generators

  @moduletag subject: "assets/FR-005/S4/provider-url-per-declared-input"
  @moduletag given: [:tenant, :scope]

  setup %{tenant: tenant, scope: scope} do
    project = Generators.project(owner_ref: tenant.id, name: "provider-url")

    [a, b, c] =
      for name <- ~w(a b c) do
        {:ok, asset} =
          Assets.store_upload(project.id, "#{name}.txt", "bytes of #{name}", scope: scope)

        on_exit(fn -> Objects.delete(asset.key) end)
        asset
      end

    %{a: a, b: b, c: c}
  end

  defp get(url), do: Req.get!(url, retry: false, decode_body: false)

  test "two declared inputs get two URLs, each reading its own object only", ctx do
    assert {:ok, urls} = ProviderInputs.urls([ctx.a.id, ctx.b.id, ctx.a.id], scope: ctx.scope)
    assert Enum.map(urls, & &1.asset_id) == [ctx.a.id, ctx.b.id]

    for {%{url: url}, asset} <- Enum.zip(urls, [ctx.a, ctx.b]) do
      response = get(url)
      assert response.status == 200
      assert response.body == "bytes of #{Path.rootname(asset.filename)}"
    end

    [%{url: url} | _] = urls
    uri = URI.parse(url)
    other = URI.to_string(%{uri | path: String.replace(uri.path, ctx.a.key, ctx.c.key)})
    assert get(other).status == 403, "a provider URL read an object it was not issued for"
  end

  @tag subject: "assets/FR-005/S4/provider-url-per-declared-input/input-scope-cannot-read-gets-no"
  test "an input the scope cannot read gets no URL at all", ctx do
    stranger = Generators.Tenancy.active_tenant()
    {:ok, stranger_scope} = Lagrange.Scope.for_tenant(stranger.id)

    assert {:error, {:input_not_readable, [id]}} =
             ProviderInputs.urls([ctx.a.id], scope: stranger_scope)

    assert id == ctx.a.id
  end

  @tag subject:
         "assets/FR-005/S4/provider-url-per-declared-input/url-refused-store-15-minutes-after"
  test "a URL is refused by the store 15 minutes after it was issued", ctx do
    issued = fn minutes -> DateTime.add(DateTime.utc_now(), -minutes * 60) end

    {:ok, [%{url: live}]} = ProviderInputs.urls([ctx.a.id], scope: ctx.scope, now: issued.(14))
    {:ok, [%{url: stale}]} = ProviderInputs.urls([ctx.a.id], scope: ctx.scope, now: issued.(16))

    assert get(live).status == 200

    assert get(stale).status in 400..403,
           "a provider URL still read 16 minutes after it was issued"
  end
end
