defmodule LagrangeHost.ProductSlicesTest do
  @moduledoc """
  `deployment/FR-006/S3`: the system slices the confinement role writes set nothing
  systemd ignores on a slice. systemd delegates only to a service or a scope, and warns at
  every reload about a slice that asks; the sandbox scopes get their controllers from the
  user manager's own delegation.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-006/S3"

  @templates Path.join(LagrangeHost.package_roles(), "confinement/templates")

  @not_on_a_slice ~w(Delegate DelegateSubgroup)

  defp settings(dir, template, unit) do
    dest = Path.join(dir, unit)

    {out, status} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [Path.join(@templates, template), dest, "lagrange_product=shop", "item=#{unit}"],
        stderr_to_stdout: true
      )

    assert status == 0, out

    for line <- dest |> File.read!() |> String.split("\n"),
        [key, _] <- [String.split(line, "=", parts: 2)],
        do: String.trim(key)
  end

  for {template, unit} <- [
        {"product.slice.j2", "shop.slice"},
        {"product-sandbox.slice.j2", "shop-sandbox.slice"}
      ] do
    test "#{unit} sets no setting systemd ignores on a slice", %{tmp_dir: dir} do
      keys = settings(dir, unquote(template), unquote(unit))

      assert "WantedBy" in keys
      assert keys -- @not_on_a_slice == keys
    end
  end
end
