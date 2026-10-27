defmodule Lagrange.Promoted.DeclareArtifactTypes.ArtifactTenancyTest do
  @moduledoc """
  `engine/FR-402/S1` -- another tenant's artifact is not visible.
  `engine/FR-402/S2` -- recording against another tenant's run is refused.
  `engine/FR-402/S3` -- an object artifact's key sits under its tenant.

  Promoted out of the archived change declare-artifact-types.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  use ExUnitProperties

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Storage.Objects

  defp record!(run, scope) do
    Engine.record_artifact!(
      %{
        run_id: run.id,
        type: :plan,
        storage: :inline,
        content: %{"goal" => "g"},
        digest: Lagrange.Engine.Digest.canonical(%{"goal" => "g"})
      },
      scope: scope
    )
  end

  setup do
    {:ok, scope_a} =
      Lagrange.Scope.for_tenant(Generators.Tenancy.active_tenant(),
        actor: Generators.Accounts.normal_actor()
      )

    {:ok, scope_b} =
      Lagrange.Scope.for_tenant(Generators.Tenancy.active_tenant(),
        actor: Generators.Accounts.normal_actor()
      )

    run_a = Generators.Engine.run(scope: scope_a)
    %{run_a: run_a, scope_a: scope_a, scope_b: scope_b}
  end

  @tag subject: "Lagrange.Engine/tenant-b-reads-none-of"
  test "engine/FR-402/S1 -- tenant B reads none of tenant A's artifacts", ctx do
    artifact = record!(ctx.run_a, ctx.scope_a)

    assert Engine.list_run_artifacts!(ctx.run_a.id, scope: ctx.scope_b) == []
    assert {:error, _} = Engine.get_artifact(artifact.id, scope: ctx.scope_b)
    assert {:ok, _} = Engine.get_artifact(artifact.id, scope: ctx.scope_a)
  end

  @tag subject: "Lagrange.Engine/recording-artifact-for-another-tenant"
  test "engine/FR-402/S2 -- recording an artifact for another tenant's run is refused", ctx do
    assert {:error, %Ash.Error.Forbidden{}} =
             Engine.record_artifact(
               %{
                 run_id: ctx.run_a.id,
                 type: :plan,
                 storage: :inline,
                 content: %{},
                 digest: "x"
               },
               scope: ctx.scope_b
             )

    refute ctx.run_a.id
           |> Engine.list_run_artifacts!(scope: ctx.scope_a)
           |> Enum.any?(&(&1.type == :plan))
  end

  @tag subject: "engine/FR-402/S3"
  property "engine/FR-402/S3 -- an artifact's object key is under its tenant's prefix" do
    uuid = StreamData.repeatedly(&Ash.UUID.generate/0)

    check all(tenant_id <- uuid, id <- uuid) do
      key = Objects.artifact_key(%{tenant_id: tenant_id, id: id})

      assert String.starts_with?(key, "#{tenant_id}/artifacts/")
      refute key |> String.split("/") |> Enum.any?(&(&1 in ["", ".", ".."]))
    end
  end
end
