defmodule LagrangeHost.ReleaseEnvTagDocTest do
  @moduledoc "`mix host.converge`'s docs say what `--tags release_env` runs, which the roles decide."
  use ExUnit.Case, async: true

  @roles LagrangeHost.package_roles()

  defp tasks(role, file), do: YamlElixir.read_from_file!(Path.join([@roles, role, "tasks", file]))

  defp tagged_import(role, file) do
    tasks(role, "main.yml")
    |> Enum.find(&(&1["ansible.builtin.import_tasks"] == file))
    |> Map.fetch!("tags")
    |> List.wrap()
  end

  defp moduledoc do
    {:docs_v1, _, _, _, %{"en" => doc}, _, _} = Code.fetch_docs(Mix.Tasks.Host.Converge)
    doc
  end

  test "the tag reaches secret generation, the platform database and the epmd stop" do
    assert "release_env" in tagged_import("accounts", "secrets.yml")
    assert "release_env" in tagged_import("platform", "release_env.yml")

    assert Enum.any?(tasks("accounts", "secrets.yml"), &(&1["name"] =~ "generated secret exists"))

    release_env = tasks("platform", "release_env.yml")
    assert Enum.any?(release_env, &(&1["ansible.builtin.import_tasks"] == "platform_db.yml"))
    assert Enum.any?(release_env, &(&1["name"] =~ "epmd stops if it is not bound to loopback"))
  end

  test "the moduledoc says so, and warns of a run without --check" do
    doc = moduledoc()

    refute doc =~ "environment only"
    assert doc =~ "generates a missing secret"
    assert doc =~ "platform database roles"
    assert doc =~ "stops an epmd"
    assert doc =~ "Without `--check`"
  end
end
