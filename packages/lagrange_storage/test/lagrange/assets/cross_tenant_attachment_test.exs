defmodule Lagrange.Assets.CrossTenantAttachmentTest do
  @moduledoc """
  `assets/FR-007/S1` — an attachment naming one tenant's tag and another
  tenant's asset is refused, **whichever** of the two the actor owns.

  ⚠️ Both directions, and that is the whole point of the test rather than
  thoroughness for its own sake. `Lagrange.Assets.Checks.OwnsBothSides` reads two
  parents, and a version that read only one would pass whichever direction
  happened to be written first. The requirement says "whichever of the two the
  actor owns" in as many words for the same reason.

  The third case — both parents foreign — is here because it is the one a
  read-policy-only implementation still refuses, so its presence keeps the two
  interesting cases honest about what they are actually grading.
  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Assets
  alias Lagrange.Storage.Objects
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    left = tenant_with_asset("left")
    right = tenant_with_asset("right")

    %{left: left, right: right}
  end

  describe "🔒 attaching across tenants" do
    @tag criterion: "assets/FR-007/S1"
    @tag subject: "Lagrange.Assets/refused-tag-foreign-side"
    test "is refused when the tag is the foreign side", %{left: left, right: right} do
      assert {:error, error} =
               attach(left.scope, left.tenant.id, left.asset.id, right.tag.id)

      assert %Ash.Error.Forbidden{} = error
      refute attached?(left.asset.id, right.tag.id)
    end

    @tag criterion: "assets/FR-007/S1"
    @tag subject: "Lagrange.Assets/refused-asset-foreign-side"
    test "is refused when the asset is the foreign side", %{left: left, right: right} do
      assert {:error, error} =
               attach(left.scope, left.tenant.id, right.asset.id, left.tag.id)

      assert %Ash.Error.Forbidden{} = error
      refute attached?(right.asset.id, left.tag.id)
    end

    @tag criterion: "assets/FR-007/S1"
    @tag subject: "Lagrange.Assets/refused-both-sides-foreign"
    test "is refused when both sides are foreign", %{left: left, right: right} do
      assert {:error, error} =
               attach(left.scope, left.tenant.id, right.asset.id, right.tag.id)

      assert %Ash.Error.Forbidden{} = error
      refute attached?(right.asset.id, right.tag.id)
    end

    # ⚠️ Not a happy-path test for its own sake. Without it, every assertion
    # above passes against a policy that refuses **everything**, which is the
    # way a both-sides check is most easily broken while looking stricter.
    @tag criterion: "assets/FR-007/S1"
    @tag subject: "Lagrange.Assets/succeeds-both-sides-actor"
    test "succeeds when both sides are the actor's own", %{left: left} do
      assert {:ok, _attachment} =
               attach(left.scope, left.tenant.id, left.asset.id, left.tag.id)

      assert attached?(left.asset.id, left.tag.id)
    end

    # The join carries its own `tenant_id`, and a caller that
    # writes someone else's onto a pair it owns would corrupt the column every
    # read policy in the domain filters on. The refusal is not a policy one --
    # `multitenancy :enforce` on `:attach` overwrites the accepted attribute
    # with the scope's tenant before any check sees it, so the claim is not
    # refused so much as *ignored*. Asserted here because the difference matters
    # to anyone reading the create policy for this guarantee and not finding it.
    @tag criterion: "assets/FR-007/S1"
    @tag subject: "Lagrange.Assets/write-tenant-id-other-scope"
    test "cannot write a tenant_id other than the scope's onto the join",
         %{left: left, right: right} do
      assert {:ok, attachment} =
               attach(left.scope, right.tenant.id, left.asset.id, left.tag.id)

      assert attachment.tenant_id == left.tenant.id
      refute attachment.tenant_id == right.tenant.id
    end
  end

  defp attach(scope, tenant_id, asset_id, tag_id) do
    Assets.attach_tag(
      %{tenant_id: tenant_id, asset_id: asset_id, tag_id: tag_id},
      scope: scope
    )
  end

  # Read outside Ash entirely, on purpose. The question is what is in the table,
  # not what any tenant is allowed to see: `Lagrange.Assets.AssetTag` is
  # attribute-multitenant, so every read through the domain is already filtered
  # by a tenant_id, and a refusal that nonetheless wrote the row under the
  # *claimed* tenant would be invisible to a scoped read of the acting one.
  defp attached?(asset_id, tag_id) do
    %{rows: [[count]]} =
      Lagrange.Platform.TestRepo.query!(
        "SELECT count(*) FROM asset_tag_attachments WHERE asset_id = $1 AND tag_id = $2",
        [Ecto.UUID.dump!(asset_id), Ecto.UUID.dump!(tag_id)]
      )

    count > 0
  end

  defp tenant_with_asset(label) do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)

    project =
      Lagrange.Platform.TestSupport.Projects.project(
        owner_ref: tenant.id,
        name: "assets-#{label}"
      )

    asset =
      Assets.reserve_asset!(
        "notes.md",
        "text/plain",
        %{tenant_id: tenant.id, project_id: project.id},
        scope: scope
      )

    tag = Assets.create_tag!(label, %{tenant_id: tenant.id}, scope: scope)

    # The key is the adapter's, derived rather than asserted against a literal;
    # this is the one place the two are compared, so a
    # resource that stopped deriving it would fail here rather than silently.
    {:ok, expected} = Objects.key(%{tenant_id: tenant.id, id: asset.id})
    assert asset.key == expected

    %{tenant: tenant, scope: scope, project: project, asset: asset, tag: tag}
  end
end
