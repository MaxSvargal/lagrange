defmodule LagrangeHost.EnvVariablesTaskTest do
  @moduledoc "The converge reads the release's environment back against the name table (`deployment/FR-122`)."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @task Path.join(LagrangeHost.package_roles(), "platform/tasks/env_variables.yml")

  defp ansible_core do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))
    version
  end

  defp converge(dir, content, vars \\ %{}) do
    env_file = Path.join(dir, "demo.env")
    File.write!(env_file, content)

    vars =
      Map.merge(
        %{
          "lagrange_release_env_file" => env_file,
          "lagrange_env_variables" => ~w(LAGRANGE_NEEDED LAGRANGE_OPTIONAL),
          "lagrange_env_required_variables" => ~w(LAGRANGE_NEEDED),
          "lagrange_env_extra_variables" => []
        },
        vars
      )

    File.write!(Path.join(dir, "vars.json"), JSON.encode!(vars))

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      tasks:
        - ansible.builtin.include_tasks: #{@task}
    """)

    LagrangeHost.LocalPlay.cmd(
      [
        "--from",
        "ansible-core==#{ansible_core()}",
        "ansible-playbook",
        "-i",
        "localhost,",
        "-e",
        "@vars.json",
        "play.yml"
      ],
      cd: dir,
      stderr_to_stdout: true,
      env: [{"ANSIBLE_NOCOLOR", "1"}]
    )
  end

  test "a file holding the table's names passes", %{tmp_dir: dir} do
    assert {_out, 0} = converge(dir, "LAGRANGE_NEEDED=x\nPRODUCT_OWN=y\n")
  end

  test "a required name left unwritten stops the converge and is named", %{tmp_dir: dir} do
    assert {out, status} = converge(dir, "LAGRANGE_OPTIONAL=x\n")
    assert status != 0
    assert out =~ "unwritten LAGRANGE_NEEDED"
  end

  test "a platform name outside the table stops the converge and is named", %{tmp_dir: dir} do
    assert {out, status} = converge(dir, "LAGRANGE_NEEDED=x\nLAGRANGE_STRAY=y\n")
    assert status != 0
    assert out =~ "not in the table LAGRANGE_STRAY"
  end

  test "a product's own platform name is held in the extra list", %{tmp_dir: dir} do
    assert {_out, 0} =
             converge(dir, "LAGRANGE_NEEDED=x\nLAGRANGE_STRAY=y\n", %{
               "lagrange_env_extra_variables" => ~w(LAGRANGE_STRAY)
             })
  end

  test "a value is never printed", %{tmp_dir: dir} do
    {out, status} = converge(dir, "LAGRANGE_STRAY=a-value-to-keep-out\n")

    assert status != 0
    refute out =~ "a-value-to-keep-out"
  end

  test "a product with no rows is not read back", %{tmp_dir: dir} do
    assert {_out, 0} =
             converge(dir, "LAGRANGE_STRAY=y\n", %{
               "lagrange_env_variables" => [],
               "lagrange_env_required_variables" => []
             })
  end

  test "the platform names the kernel and instance lines write pass without a product extension",
       %{tmp_dir: dir} do
    {:ok, defaults} =
      YamlElixir.read_from_file(
        Path.join(LagrangeHost.package_roles(), "platform/defaults/main.yml")
      )

    assert {_out, 0} =
             converge(
               dir,
               "LAGRANGE_NEEDED=x\nLAGRANGE_BASE_DOMAIN=a\nLAGRANGE_CADDY_RECONCILER=0\n" <>
                 "LAGRANGE_PLATFORM_UPSTREAM=b\nLAGRANGE_INSTANCE=c\n",
               %{"lagrange_env_extra_variables" => defaults["lagrange_env_extra_variables"]}
             )
  end
end
