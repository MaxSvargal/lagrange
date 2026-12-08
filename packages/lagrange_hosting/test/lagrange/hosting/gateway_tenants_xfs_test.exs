defmodule Lagrange.Hosting.GatewayTenantsXfsTest do
  @moduledoc "`sandbox/FR-339`: a gateway's tenants image is XFS with reflink and project quotas, one per tenant directory."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @role Path.expand("../../../priv/ansible/roles/gateway", __DIR__)
  @image Path.join(LagrangeHost.package_roles(), "storage/tasks/image.yml")
  @helper Path.join(@role, "files/lagrange-tenant-quotas")

  defp tenants_image do
    @role
    |> Path.join("tasks/main.yml")
    |> YamlElixir.read_from_file!()
    |> Enum.find(&(get_in(&1, ["vars", "lagrange_img", "what"]) == "tenant"))
    |> get_in(["vars", "lagrange_img"])
  end

  defp render(dir, text, vars) do
    source = Path.join(dir, "expr.j2")
    dest = Path.join(dir, "expr.out")
    File.write!(source, text)

    {out, status} =
      System.cmd(@render, [source, dest | vars],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  test "the tenants image is made with reflink and mounted with project quotas", %{tmp_dir: dir} do
    image = tenants_image()

    assert image["mkfs"] =~ ~r/^mkfs\.xfs\b/
    assert image["mkfs"] =~ " -m reflink=1"
    assert image["fstype"] == "xfs"
    assert "prjquota" in String.split(image["opts"], ",")
    assert image["quota"] == true

    tasks = File.read!(@image)

    assert tasks =~
             "{{ lagrange_img.mkfs | default('mkfs.ext4 -q -F') }} -L {{ lagrange_img.label }}"

    assert tasks =~ "fstype: \"{{ lagrange_img.fstype | default('ext4') }}\""
    assert tasks =~ "opts: \"{{ lagrange_img.opts }}\""

    assert render(dir, image["label"], ["lagrange_product=axonn"]) == "axonn-tenant"
    assert String.length(render(dir, image["label"], ["lagrange_product=reelsberry"])) <= 12
  end

  test "each tenant directory gets one project id and its hard limit on every pass", %{
    tmp_dir: dir
  } do
    root = Path.join(dir, "tenants")
    bin = Path.join(dir, "bin")
    log = Path.join(dir, "xfs_quota.log")
    projects = Path.join(dir, "etc/tenant-projects")
    for tenant <- ~w(t-a t-b), do: File.mkdir_p!(Path.join(root, tenant))
    File.write!(Path.join(root, "loose-file"), "")
    File.mkdir_p!(bin)

    double = Path.join(bin, "xfs_quota")
    File.write!(double, "#!/bin/sh\nprintf '%s|' \"$@\" >> #{log}\necho >> #{log}\n")
    File.chmod!(double, 0o755)

    run = fn ->
      {out, status} =
        System.cmd("sh", [@helper, root, "512", projects],
          env: [{"PATH", bin <> ":" <> System.get_env("PATH")}],
          stderr_to_stdout: true
        )

      assert status == 0, out
    end

    run.()
    run.()

    assert File.read!(projects) == "t-a:1000\nt-b:1001\n"

    calls = log |> File.read!() |> String.split("\n", trim: true)

    assert Enum.filter(calls, &(&1 =~ "project -s")) == [
             "-x|-c|project -s -p #{root}/t-a 1000|#{root}|",
             "-x|-c|project -s -p #{root}/t-b 1001|#{root}|"
           ]

    assert Enum.count(calls, &(&1 == "-x|-c|limit -p bhard=512m 1000|#{root}|")) == 2
    assert Enum.count(calls, &(&1 == "-x|-c|limit -p bhard=512m 1001|#{root}|")) == 2
  end

  test "the quota unit passes the tenants root, the role's limit and the projects file" do
    unit =
      @role
      |> Path.join("tasks/tenant_quotas.yml")
      |> YamlElixir.read_from_file!()
      |> Enum.find(&(get_in(&1, ["ansible.builtin.copy", "dest"]) =~ "tenant-quotas.service"))
      |> get_in(["ansible.builtin.copy", "content"])

    assert unit =~
             "ExecStart=/usr/local/sbin/{{ lagrange_product }}-tenant-quotas {{ lagrange_gateway_workspace }} {{ lagrange_tenant_quota_mb }} {{ lagrange_tenant_projects }}"

    assert unit =~ "RequiresMountsFor={{ lagrange_gateway_workspace }}"
  end
end
