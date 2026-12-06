defmodule LagrangeHost.BasePackagesTest do
  @moduledoc """
  The base role's apt task installs what the platform runs on the host (`deployment/FR-033`),
  and a list the loop play adds to is platform default + extension part + host part, merged and
  never replaced (`deployment/FR-405`).
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @roles LagrangeHost.package_roles()
  @role Path.join(@roles, "base")
  @fixtures Path.expand("fixtures", __DIR__)

  defp defaults, do: YamlElixir.read_from_file!(Path.join(@role, "defaults/main.yml"))

  defp apt_name do
    [name] =
      for %{"ansible.builtin.apt" => %{"name" => name}} <-
            YamlElixir.read_from_file!(Path.join(@role, "tasks/base_packages.yml")),
          do: name

    name
  end

  # What the apt task installs: the variables its `name` expression sums, each read from the
  # role's defaults and then from `vars`, which stand for the play's and the inventory's.
  defp installed(vars) do
    scope = Map.merge(defaults(), vars)

    for var <- Regex.scan(~r/\b(lagrange_base_\w+)\b/, apt_name(), capture: :all_but_first),
        package <- Map.fetch!(scope, hd(var)),
        do: package
  end

  defp loop_play(root, registered \\ [], dirs \\ [@roles]) do
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)

    LagrangeHost.load(root)
    |> LagrangeHost.Playbook.derive(root, registered, dirs)
    |> Map.fetch!("site.yml")
    |> YamlElixir.read_from_string!()
    |> hd()
  end

  test "deployment/FR-033: the apt task installs inotify-tools, which a file watcher on the host runs" do
    assert "inotify-tools" in installed(%{})
  end

  describe "deployment/FR-405" do
    @describetag scenario: "deployment/FR-405/S1"

    test "S1: the loop play's extra packages are the kernel's, each registered manifest's and the product's, each once",
         %{tmp_dir: root} do
      ext = Path.join(root, "ext/roles")
      File.mkdir_p!(ext)

      File.write!(
        Path.join(ext, "roles.exs"),
        ~s|%{extension: Fixture.Ext, packages: ~w(ghostscript zip)}|
      )

      product = Path.join(root, "ops/ansible/roles")
      File.mkdir_p!(product)
      File.write!(Path.join(product, "roles.exs"), ~s|%{packages: ~w(qpdf poppler-utils)}|)

      play = loop_play(root, [Fixture.Ext], [@roles, ext])

      assert play["vars"]["lagrange_base_extra_packages"] ==
               ~w(tmux inotify-tools dbus-user-session zip python3-yaml ghostscript qpdf poppler-utils)
    end

    test "S1: an extension the product does not register adds nothing", %{tmp_dir: root} do
      ext = Path.join(root, "ext/roles")
      File.mkdir_p!(ext)

      File.write!(
        Path.join(ext, "roles.exs"),
        ~s|%{extension: Fixture.Ext, packages: ~w(ghostscript)}|
      )

      play = loop_play(root, [], [@roles, ext])

      assert play["vars"]["lagrange_base_extra_packages"] ==
               ~w(tmux inotify-tools dbus-user-session zip python3-yaml)
    end

    @tag scenario: "deployment/FR-405/S2"
    test "S2: a play generated for the loop host never sets the host part", %{tmp_dir: root} do
      play = loop_play(root)

      refute Map.has_key?(play["vars"], "lagrange_base_host_packages")
      refute inspect(play) =~ "lagrange_base_host_packages"
      assert defaults()["lagrange_base_host_packages"] == []
    end

    @tag scenario: "deployment/FR-405/S3"
    test "S3: the apt task installs the base list, the play's part and the inventory's part" do
      assert apt_name() =~
               ~r/lagrange_base_packages \+ lagrange_base_extra_packages \+ lagrange_base_host_packages/

      packages =
        installed(%{
          "lagrange_base_extra_packages" => ["tmux"],
          "lagrange_base_host_packages" => ["qpdf", "poppler-utils"]
        })

      assert Enum.all?(["inotify-tools", "tmux", "qpdf", "poppler-utils"], &(&1 in packages))
    end

    @tag scenario: "deployment/FR-405/S3"
    test "S3: the loop play and its molecule scenario install zip, which a product's hook tests run",
         %{tmp_dir: root} do
      molecule = Path.join(@roles, "../molecule/loop_host/loop.yml")

      assert "zip" in loop_play(root)["vars"]["lagrange_base_extra_packages"]
      assert "zip" in YamlElixir.read_from_file!(molecule)["lagrange_base_extra_packages"]
    end
  end
end
