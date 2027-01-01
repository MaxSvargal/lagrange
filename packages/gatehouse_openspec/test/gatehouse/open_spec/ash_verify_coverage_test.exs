defmodule Gatehouse.OpenSpec.AshVerifyCoverageTest.Item do
  @moduledoc false
  use Ash.Resource, domain: Gatehouse.OpenSpec.AshVerifyCoverageTest.Shop

  attributes do
    uuid_primary_key(:id)
    attribute(:label, :string)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyCoverageTest.Shop do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Gatehouse.OpenSpec.AshVerifyCoverageTest.Item)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyCoverageTest.Registry do
  @moduledoc false
  @behaviour Gatehouse.OpenSpec.AshVerify.CoverageRegistry

  @impl true
  def keys(root) do
    case File.read(Path.join(root, "registry.txt")) do
      {:ok, text} -> {:ok, String.split(text)}
      {:error, _} -> {:unavailable, "no registry.txt"}
    end
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyCoverageTest do
  # protects: a contract's coverage keys are held against the product's registry, and without one they are never read as satisfied (verification/FR-1221)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.AshVerify
  alias Gatehouse.OpenSpec.AshVerify.Output
  alias Gatehouse.OpenSpec.AshVerifyCoverageTest.{Registry, Shop}
  alias Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp grade(tmp, coverage, settings \\ [coverage_registry: Registry]) do
    TreeFixture.config(tmp, ash_verify: [domains: [Shop]] ++ settings)

    TreeFixture.change(tmp, "add-item", %{
      "contract.yaml" => """
      #{coverage}
      resources:
        - module: Gatehouse.OpenSpec.AshVerifyCoverageTest.Item
          attributes: [{name: label}]
      """
    })

    AshVerify.grade("add-item", AshVerify.settings(tmp))
  end

  @tag scenario: "verification/FR-1221/S1"
  test "a key the registry lacks is exit 3 and named", %{tmp_dir: tmp} do
    TreeFixture.put(tmp, "registry.txt", "sales.price\n")

    assert {%{"unknown_coverage_keys" => ["sales.discount"]} = result, 3} =
             grade(tmp, ~s(coverage_keys: ["sales.discount", "sales.price"]))

    assert result["ungraded_keys"] == []
    assert {:error, "  ? sales.discount"} in Output.lines(result, 3)
    assert {%{"unknown_coverage_keys" => ["7"]}, 3} = grade(tmp, "coverage_keys: [7]")
  end

  test "an unavailable registry is a note and grades no key", %{tmp_dir: tmp} do
    assert {%{"unknown_coverage_keys" => [], "notes" => [note]}, 0} =
             grade(tmp, ~s(coverage_keys: ["sales.discount"]))

    assert note =~ "no registry.txt"
    assert {%{"notes" => []}, 0} = grade(tmp, "")
  end

  @tag scenario: "verification/FR-1221/S2"
  test "keys the registry holds grade 0", %{tmp_dir: tmp} do
    TreeFixture.put(tmp, "registry.txt", "sales.price\nsales.discount\n")

    assert {%{"unknown_coverage_keys" => [], "notes" => []}, 0} =
             grade(tmp, ~s(coverage_keys: ["sales.discount"]))
  end

  @tag scenario: "verification/FR-1221/S3"
  test "with no registry set the keys are ungraded", %{tmp_dir: tmp} do
    assert {%{"ungraded_keys" => ["contract: coverage_keys"]}, 3} =
             grade(tmp, ~s(coverage_keys: ["sales.discount"]), [])
  end
end
