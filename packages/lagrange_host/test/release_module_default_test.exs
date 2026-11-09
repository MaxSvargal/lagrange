defmodule LagrangeHost.ReleaseModuleDefaultTest do
  @moduledoc "`platform/FR-224`: the setup and rehearsal units run the framework's release module unless the product names its own."
  use ExUnit.Case, async: true

  @roles Path.join(LagrangeHost.priv(), "ansible/roles")

  defp default(role, name) do
    [value] =
      Regex.run(~r/^#{name}: (.+)$/m, File.read!(Path.join(@roles, "#{role}/defaults/main.yml")),
        capture: :all_but_first
      )

    value
  end

  defp render(template, vars) do
    Regex.replace(~r/\{\{ (\w+) \}\}/, File.read!(Path.join(@roles, template)), fn whole, name ->
      Map.get(vars, name, whole)
    end)
  end

  @tag scenario: "platform/FR-224/S1"
  @tag subject: "platform/FR-224/S1/the-setup-unit-runs-the-framework"
  test "a product named my_shop gets a setup unit that runs the framework's setup" do
    vars = %{
      "lagrange_product" => "my_shop",
      "lagrange_release_bin" => "/opt/my_shop/current/bin/my_shop",
      "lagrange_slot_bin" => "/opt/my_shop/a/bin/my_shop",
      "lagrange_release_module" => default("platform", "lagrange_release_module")
    }

    for template <- ~w(product-setup.service.j2 product-setup@.service.j2) do
      assert render("platform/templates/#{template}", vars) =~
               ~r/^ExecStart=\S+ eval Lagrange\.Platform\.Release\.setup\(\)$/m
    end
  end

  @tag scenario: "platform/FR-224/S1"
  @tag subject: "platform/FR-224/S1/the-rehearsal-unit-runs-the-framework"
  test "the rehearsal export calls the framework's export" do
    module = default("backups", "lagrange_backup_rehearsal_module")

    assert render("backups/templates/product-rehearsal-export.j2", %{
             "lagrange_backup_rehearsal_module" => module
           }) =~ ~s(eval "Lagrange.Platform.Release.rehearsal_export)
  end
end
