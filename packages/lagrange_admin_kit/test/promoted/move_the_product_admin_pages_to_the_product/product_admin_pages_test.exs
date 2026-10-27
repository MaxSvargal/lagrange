# Promoted from openspec/changes/move-the-product-admin-pages-to-the-product/contract/product_admin_pages_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Promoted.MoveTheProductAdminPagesToTheProduct.ProductAdminPagesTest do
  @moduledoc """
  `admin-console/FR-059/S1` -- the platform admin names no product module.
  `admin-console/FR-059/S2` -- no platform admin file names a product page.
  """
  use ExUnit.Case, async: true

  @product_pages ~w(CaptureLive TemplateLive ItemLive CaptureImageController StudioHandoffController)

  defp lib_files, do: Path.wildcard(Path.expand("../../../lib/**/*.ex", __DIR__))

  @tag scenario: "admin-console/FR-059/S1"
  @tag subject: "admin-console/FR-059/S1/the-layer-check-reports-no-upward-line"
  test "every module the admin kit calls resolves with no product app compiled" do
    {:ok, modules} = :application.get_key(:lagrange_admin_kit, :modules)

    unresolved =
      for module <- modules,
          {:ok, {^module, [imports: imports]}} =
            :beam_lib.chunks(:code.which(module), [:imports]),
          callee <- imports |> Enum.map(&elem(&1, 0)) |> Enum.uniq(),
          not Code.ensure_loaded?(callee),
          uniq: true,
          do: "#{inspect(module)} -> #{inspect(callee)}"

    assert unresolved == [], Enum.join(unresolved, "\n")
  end

  @tag scenario: "admin-console/FR-059/S2"
  @tag subject: "admin-console/FR-059/S2/no-platform-admin-file-names-a-product"
  test "no platform admin file names a product page module" do
    named =
      for file <- lib_files(),
          source = File.read!(file),
          page <- @product_pages,
          source =~ ~r/\b#{page}\b/,
          do: "#{Path.basename(file)}: #{page}"

    assert named == [], Enum.join(named, "\n")
  end
end
