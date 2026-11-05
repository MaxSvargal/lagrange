defmodule Lagrange.Assets.StorageKeyIsDerivedAndConfinedTest do
  @moduledoc """
  Contract scenario `assets/store-project-assets/S2` — `assets/FR-001`.

  An object key is derived from the tenant and the asset, and from nothing a
  caller supplies. This grades three separate claims, and the third is the one
  a weaker test loses:

    1. A derived key is under its tenant's prefix.
    2. No input produces a key that escapes it.
    3. The refusal names the **field** and never the value.

  ⚠️ (3) is not a style rule. A refusal that echoes the segment puts
  attacker-shaped bytes into a log line that something else reads back later,
  and the whole tree's boundary code — `Lagrange.Storage.Filesystem.segment/2`,
  `Lagrange.ModelAccess.Cli.Env`'s env-pair check — withholds it for that reason. A test
  that asserts only "it errors" passes against a version that leaks.

  ⚠️ There is deliberately no test that a *supplied* key is honoured, because
  there is no function that takes one. Absence of a code path is graded by the
  module's shape, not by an assertion; `Lagrange.Engine.Roles.Base`'s moduledoc
  records why observing absence grades nothing on its own.

  ## Promoted out of an archived change

  Written as `store-project-assets`'s scenario `assets/store-project-assets/S2`, and moved here when
  that change archived. A scenario test grades a contract once, under
  `mix gatehouse.openspec.ash_verify`, and stops running the day the change is filed;
  the behaviour it grades does not stop mattering. This is the copy that runs
  every day. See `openspec/changes/archive/2026-09-01-store-project-assets/`
  for the contract it was written against.

  """
  use ExUnit.Case, async: true

  # ⚠️ A moduletag, not a per-test tag. `mix gatehouse.openspec.ash_verify` runs this file
  # with `--only scenario:<id>`, and under `--only` an untagged test does not
  # run at all -- a file whose tag sat on one test would grade that one test and
  # report the whole scenario green.

  alias Lagrange.Storage.Objects

  @tenant "018f2c1a-6d3e-7a4b-9c8d-0e1f2a3b4c5d"
  @asset "018f2c1a-6d3e-7a4b-9c8d-0e1f2a3b4c60"

  describe "a derived key" do
    @tag criterion: "assets/store-project-assets/S2"
    @tag subject: "Lagrange.Storage.Objects/under-tenant-prefix-prefix-module"
    test "is under its tenant's prefix, and the prefix is the module's own" do
      assert {:ok, key} = Objects.key(%{tenant_id: @tenant, id: @asset})
      assert {:ok, prefix} = Objects.tenant_prefix(@tenant)

      # Against the derivation rather than against a literal: a test carrying
      # its own copy of the layout passes after the layout changes underneath it.
      assert String.starts_with?(key, prefix)
      assert key =~ @asset
    end

    @tag criterion: "assets/store-project-assets/S2"
    @tag subject: "Lagrange.Storage.Objects/separates-two-id-spaces-literal"
    test "separates the two id spaces with a literal, so they cannot collide" do
      # Same UUID used as both. Without the interposed `assets/` segment the
      # key would be `<id>/<id>` and a workspace-shaped key would be
      # indistinguishable from an asset-shaped one.
      assert {:ok, key} = Objects.key(%{tenant_id: @tenant, id: @tenant})
      assert key == "#{@tenant}/assets/#{@tenant}"
    end

    @tag criterion: "assets/store-project-assets/S2"
    @tag subject: "Lagrange.Storage.Objects/decided-asset-identity-anything-beside"
    test "is decided by the asset's own identity, not by anything beside it" do
      # Extra keys on the map are ignored rather than consulted. A caller
      # cannot smuggle a key in as an additional field.
      assert Objects.key(%{tenant_id: @tenant, id: @asset}) ==
               Objects.key(%{
                 tenant_id: @tenant,
                 id: @asset,
                 key: "somewhere/else",
                 filename: "../../etc/passwd"
               })
    end
  end

  describe "a segment that would escape its prefix" do
    # Each of these is refused rather than repaired. ⚠️ Repairing is the
    # dangerous option: a stripped `..` yields a key that is safe and is not
    # the key anybody asked for, so a caller with a bug gets a successful write
    # to the wrong object.
    escapes = [
      {"traversal", ".."},
      {"single dot", "."},
      {"a leading separator", "/absolute"},
      {"an embedded separator", "tenant/other"},
      {"a windows separator", "tenant\\other"},
      {"a percent-encoded separator", "tenant%2Fother"},
      {"a percent-encoded traversal", "%2E%2E"},
      {"a lowercase percent-encoded traversal", "%2e%2e"},
      {"a NUL byte", "tenant\0other"},
      {"a leading dot", ".hidden"},
      {"the empty segment", ""}
    ]

    for {label, value} <- escapes do
      @value value

      @tag criterion: "assets/store-project-assets/S2"
      @tag subject: "Lagrange.Storage.Objects/refused-tenant-carries/#{label}"
      test "is refused when the tenant carries #{label}" do
        assert {:error, {:unsafe_object_segment, :tenant_id}} =
                 Objects.key(%{tenant_id: @value, id: unquote(@asset)})
      end

      @tag criterion: "assets/store-project-assets/S2"
      @tag subject: "Lagrange.Storage.Objects/refused-asset-carries/#{label}"
      test "is refused when the asset carries #{label}" do
        assert {:error, {:unsafe_object_segment, :asset_id}} =
                 Objects.key(%{tenant_id: unquote(@tenant), id: @value})
      end
    end

    @tag criterion: "assets/store-project-assets/S2"
    @tag subject: "Lagrange.Storage.Objects/refused-string"
    test "is refused when it is not a string at all" do
      assert {:error, {:unsafe_object_segment, :tenant_id}} =
               Objects.key(%{tenant_id: nil, id: @asset})

      assert {:error, {:unsafe_object_segment, :asset_id}} =
               Objects.key(%{tenant_id: @tenant, id: 42})
    end
  end

  describe "the refusal" do
    @tag criterion: "assets/store-project-assets/S2"
    @tag subject: "Lagrange.Storage.Objects/names-field-carries-part-value"
    test "names the field and carries no part of the value" do
      # A value distinctive enough that its appearance anywhere in the term is
      # unambiguous, and shaped like what an attacker would actually send.
      secret = "../../other-tenant/assets/UNIQUE-MARKER-4f2a"

      assert {:error, refusal} = Objects.key(%{tenant_id: secret, id: @asset})

      # ⚠️ `inspect/1` over the WHOLE term, not a field check: the value must
      # not reach the error by any route, including nested inside a struct or
      # a message string a future version adds.
      refute inspect(refusal) =~ "UNIQUE-MARKER"
      refute inspect(refusal) =~ ".."
      assert refusal == {:unsafe_object_segment, :tenant_id}
    end
  end

  describe "an incomplete identity" do
    @tag criterion: "assets/store-project-assets/S2"
    @tag subject: "Lagrange.Storage.Objects/names-missing-rather-deriving-partial"
    test "names what is missing rather than deriving a partial key" do
      assert {:error, {:identity_incomplete, [:id]}} = Objects.key(%{tenant_id: @tenant})
      assert {:error, {:identity_incomplete, [:tenant_id]}} = Objects.key(%{id: @asset})

      assert {:error, {:identity_incomplete, missing}} = Objects.key(%{})
      assert Enum.sort(missing) == [:id, :tenant_id]
    end
  end
end
