defmodule Lagrange.Assets.AssetBytesRoundTripTest do
  @moduledoc """
  Contract scenario `assets/store-project-assets/S5` — `assets/FR-004`.

  ⚠️ **Against real Garage** (`requires: [docker]`): a stub graded against
  itself grades the stub (Principle IX).

  Only a real store answers whether the bytes that come back are the bytes that
  went in, through SigV4 signing, a content type the store may rewrite, and a
  body Req may decide to decode.

  Three claims, and the third is the one this scenario is really for:

    1. Bytes written under a derived key come back **byte-identical**, not
       merely the same length.
    2. A `:reserved` row whose put never completed is not an available asset
       anywhere -- absent from the project's assets, and with no object behind
       it.
    3. That row is still findable, so the residue of a crash between the two
       halves can be swept later rather than being invisible.

  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  # ⚠️ A moduletag, not a per-test tag: under `--only scenario:<id>` an
  # untagged test does not run, so a tag on one test would grade that test and
  # report the whole scenario green.

  alias Lagrange.Assets
  alias Lagrange.Storage.Objects
  alias Lagrange.Platform.TestSupport.Generators

  # A real PNG header followed by bytes chosen to break a lossy path: a NUL, a
  # high byte, and a CRLF. A store or a client that decoded, re-encoded or
  # newline-translated the body would return something that is still a PNG to
  # the sniffer and is not this.
  @bytes <<0x89, "PNG\r\n", 0x1A, "\n", 0, 0, 0, 13, "IHDR", 0xFF, 0xFE, 0, "\r\n", 0x80>>

  setup do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)

    project =
      Lagrange.Platform.TestSupport.Projects.project(owner_ref: tenant.id, name: "round-trip")

    %{tenant: tenant, scope: scope, project: project}
  end

  describe "the round trip" do
    @tag criterion: "assets/store-project-assets/S5"
    @tag subject: "Lagrange.Assets/returns-bytes-written-byte-byte"
    test "returns the bytes that were written, byte for byte",
         %{scope: scope, project: project} do
      assert {:ok, asset} = Assets.store_upload(project.id, "photo.png", @bytes, scope: scope)
      on_exit(fn -> Objects.delete(asset.key) end)

      assert asset.state == :stored
      assert asset.media_type == "image/png"
      assert asset.byte_size == byte_size(@bytes)

      assert {:ok, %{body: body, content_type: content_type}} = Objects.get(asset.key)

      # ⚠️ Equality on the bytes, not on the size. A length assertion passes
      # against a body that was decoded and re-encoded, which is exactly the
      # failure a real store can produce and a stub cannot.
      assert body == @bytes
      assert content_type == "image/png"
    end

    @tag criterion: "assets/store-project-assets/S5"
    @tag subject: "Lagrange.Assets/puts-object-under-derived-key"
    test "puts the object under the derived key and nowhere else",
         %{tenant: tenant, scope: scope, project: project} do
      assert {:ok, asset} = Assets.store_upload(project.id, "notes.md", "# Notes\n", scope: scope)
      on_exit(fn -> Objects.delete(asset.key) end)

      assert {:ok, key} = Objects.key(asset)
      assert asset.key == key

      assert {:ok, prefix} = Objects.tenant_prefix(tenant.id)
      assert String.starts_with?(asset.key, prefix)
    end
  end

  describe "a crash between the two halves" do
    # Reserved and never put is not an available asset, and
    # It is still there to be found.
    @tag criterion: "assets/store-project-assets/S5"
    @tag subject: "Lagrange.Assets/leaves-row-available-object-behind"
    test "leaves a row that is not available and has no object behind it",
         %{scope: scope, project: project} do
      assert {:ok, reserved} =
               Assets.reserve_asset(
                 "half-written.png",
                 "image/png",
                 %{tenant_id: project.owner_ref, project_id: project.id},
                 scope: scope
               )

      assert reserved.state == :reserved

      assert Assets.list_assets_for_project!(project.id, scope: scope) == []
      assert {:error, :object_not_found} = Objects.get(reserved.key)

      assert [%{id: found, state: :reserved}] = Assets.list_assets!(scope: scope)
      assert found == reserved.id
    end

    @tag criterion: "assets/store-project-assets/S5"
    @tag subject: "Lagrange.Assets/stored-asset-removal-takes-object"
    test "a stored asset's removal takes the object with it",
         %{scope: scope, project: project} do
      {:ok, asset} = Assets.store_upload(project.id, "photo.png", @bytes, scope: scope)

      assert {:ok, _} = Objects.get(asset.key)
      assert :ok = Assets.remove_asset(asset, scope: scope)

      assert {:error, :object_not_found} = Objects.get(asset.key)
      assert Assets.list_assets!(scope: scope) == []
    end
  end
end
