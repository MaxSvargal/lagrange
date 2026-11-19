defmodule LagrangeHost.VarsMapTest do
  @moduledoc """
  The framework checkout (`LAGRANGE_PATH`) and its pins file
  (`LAGRANGE_SERVICES_FILE`) come from the environment a caller passes, and
  fall back to `deps/lagrange` under the product's root when it names none.
  """
  # guards: LagrangeHost.converge/3, LagrangeHost.ServicesOutdated.read/2
  use ExUnit.Case, async: true

  alias LagrangeHost.ServicesOutdated

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp product(root) do
    put(root, "ops/host.exs", inspect(%{release: "demo", roles: "ops/host_roles"}))
    put(root, "ops/ansible/tools.pin", "ANSIBLE_CORE=2.18.6\n")

    put(
      root,
      "ops/ansible/inventory/hosts.yml",
      "all:\n  hosts:\n    localhost:\n      ansible_connection: local\n"
    )

    put(root, "ops/ansible/site.yml", "- hosts: all\n  gather_facts: false\n  roles: [base]\n")
    LagrangeHost.load(root)
  end

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp services_file(root, vars) do
    {_exe, _args, opts} = LagrangeHost.converge(product(root), root, vars: vars)
    opts |> Keyword.fetch!(:env) |> List.keyfind("LAGRANGE_SERVICES_FILE", 0) |> elem(1)
  end

  describe "the pins file a converge hands Ansible" do
    test "is under deps/lagrange when the environment names no checkout", %{tmp_dir: root} do
      assert services_file(root, %{}) == Path.join(root, "deps/lagrange/services.env")
    end

    test "is under the checkout LAGRANGE_PATH names", %{tmp_dir: root} do
      assert services_file(root, %{"LAGRANGE_PATH" => "/srv/lagrange"}) ==
               "/srv/lagrange/services.env"
    end
  end

  describe "the pins ServicesOutdated reads" do
    setup %{tmp_dir: root} do
      put(root, "deps/lagrange/services.env", "LAGRANGE_CADDY_APT=2.11.7\n")
      put(root, "elsewhere/services.env", "LAGRANGE_CADDY_APT=2.11.9\n")
      :ok
    end

    test "come from deps/lagrange when LAGRANGE_SERVICES_FILE is unset or empty", %{
      tmp_dir: root
    } do
      assert ServicesOutdated.read(root, vars: %{}) == %{"LAGRANGE_CADDY_APT" => "2.11.7"}

      assert ServicesOutdated.read(root, vars: %{"LAGRANGE_SERVICES_FILE" => ""}) ==
               %{"LAGRANGE_CADDY_APT" => "2.11.7"}
    end

    test "come from the file LAGRANGE_SERVICES_FILE names", %{tmp_dir: root} do
      file = Path.join(root, "elsewhere/services.env")

      assert ServicesOutdated.read(root, vars: %{"LAGRANGE_SERVICES_FILE" => file}) ==
               %{"LAGRANGE_CADDY_APT" => "2.11.9"}
    end
  end
end
