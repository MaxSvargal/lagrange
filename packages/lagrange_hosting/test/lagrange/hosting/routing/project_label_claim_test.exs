defmodule Lagrange.Hosting.Routing.ProjectLabelClaimTest do
  @moduledoc """
  The shape ban fires at the write.

  `the_label_to_hostname_map_is_injective_test.exs` grades the rule; this grades
  that `:claim` runs it. The two are separable defects: a correct rule nobody
  applied at the write leaves a project holding a label the registration's
  `unique_hostname` index can never let it be addressed on — a half-provisioned
  state rather than a refusal, which is the failure mode `routing/FR-042`
  names.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.Routing.Label

  @tag subject: "Lagrange.Hosting.Routing/label-ending-staging-qualifier-refused"
  test "a label ending in the staging qualifier is refused" do
    assert {:error, error} = claim("sunny-harbor-" <> Label.staging_qualifier())
    assert refused_label?(error)
  end

  @tag subject: "Lagrange.Hosting.Routing/label-ending-hyphen-six-hexadecimal-characters-refused"
  test "a label ending in a hyphen and six hexadecimal characters is refused" do
    assert {:error, error} = claim("my-facade")
    assert refused_label?(error)
  end

  @tag subject: "Lagrange.Hosting.Routing/label-whose-trailing-segment-six-hexadecimal-characters"
  test "a label whose trailing segment is six hexadecimal characters but unhyphenated is accepted" do
    # ⚠️ The ban is on `-<6 hex>`, not on a label that happens to be six hex
    # characters. `facade` produces no hostname any other label can produce.
    assert {:ok, label} = claim("facade")
    assert label.label == "facade"
  end

  @tag subject: "Lagrange.Hosting.Routing/label-ending-eight-hexadecimal-characters-accepted"
  test "a label ending in eight hexadecimal characters is accepted" do
    # No development address has that shape, so refusing it would cost a name
    # for nothing.
    assert {:ok, _label} = claim("my-deadbeef")
  end

  defp claim(label) do
    Lagrange.Hosting.Routing.claim_project_label(
      %{
        project_id: Ash.UUID.generate(),
        label: label,
        tenant_id: Ash.UUID.generate()
      },
      authorize?: false
    )
  end

  defp refused_label?(%Ash.Error.Invalid{errors: errors}) do
    Enum.any?(errors, &match?(%{field: :label}, &1))
  end

  defp refused_label?(_error), do: false
end
