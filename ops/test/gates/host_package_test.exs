defmodule Ops.Gates.HostPackageTest do
  @moduledoc "`deployment/FR-083/S2`: a product name in the host package is refused."
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @tag scenario: "deployment/FR-083/S2"
  test "a product name in the host package fails naming the file and line", %{tmp_dir: dir} do
    SourceRules.load()
    put(dir, "packages/lagrange_host/priv/bin/tool.sh", "#!/bin/sh\ncd apps/builder\n")
    put(dir, "packages/lagrange_host/lib/lagrange_host.ex", "defmodule LagrangeHost do\nend\n")

    put(
      dir,
      "packages/lagrange_host/priv/ansible/main.yml",
      "- file: tenant_accounts.yml\n  when: lagrange_host_tenant\n- {key: TENANT_ID}\n"
    )

    assert [
             %{file: "packages/lagrange_host/priv/ansible/main.yml", line: 3},
             %{file: "packages/lagrange_host/priv/bin/tool.sh", line: 2}
           ] = Enum.sort_by(SourceRules.findings(dir, "host_package_names_no_product"), & &1.file)
  end
end
