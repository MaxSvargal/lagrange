defmodule LagrangeHost.GeneratedSecretsRefusalTest do
  @moduledoc "`deployment/FR-212`: a host that has converged refuses to replace a marked secret."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @role Path.join(LagrangeHost.package_roles(), "accounts")
  @marked ~w(SANDBOX_CREDENTIAL_KEY PLATFORM_DB_PASSWORD)
  @unmarked ~w(SECRET_KEY_BASE)

  defp table do
    for(
      name <- @marked,
      do: %{name: name, irreplaceable: true, gen: "printf new", owner: "nobody"}
    ) ++
      for name <- @unmarked, do: %{name: name, gen: "printf new", owner: "nobody"}
  end

  # The directory task needs root, and the read-back after generation reads GNU `stat`.
  defp tasks_up_to_generation do
    @role
    |> Path.join("tasks/secrets.yml")
    |> YamlElixir.read_from_file!()
    |> Enum.take_while(&(&1["name"] != "The secret files, read once"))
    |> Enum.reject(& &1["ansible.builtin.file"])
    |> JSON.encode!()
  end

  defp converge(dir, opts \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(secrets(dir))
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "chown"), "#!/bin/sh\nexit 0\n")
    File.chmod!(Path.join(bin, "chown"), 0o755)
    File.write!(Path.join(dir, "tasks.yml"), tasks_up_to_generation())

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      vars_files:
        - #{@role}/defaults/main.yml
      tasks:
        - ansible.builtin.import_tasks: tasks.yml
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    framework =
      case Keyword.get(opts, :framework, []) do
        :default -> %{lagrange_product_accounts: %{serve: %{name: "nobody"}}}
        rows -> %{lagrange_framework_secrets: rows}
      end

    vars =
      framework
      |> Map.merge(%{
        lagrange_product: "demo",
        lagrange_restore: Keyword.get(opts, :restore, false),
        lagrange_secrets_dir: secrets(dir),
        lagrange_restore_env_file: env_file(dir),
        lagrange_generated_secrets:
          Keyword.get(opts, :table, table()) ++ Keyword.get(opts, :rows, []),
        lagrange_env_renames: Keyword.get(opts, :renames, [])
      })
      |> JSON.encode!()

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local -e) ++
        [vars, "play.yml"] ++ Keyword.get(opts, :flags, []),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp secrets(dir), do: Path.join(dir, "secrets")
  defp env_file(dir), do: Path.join(dir, "demo.env")
  defp held(dir), do: dir |> secrets() |> File.ls!() |> Enum.sort()

  defp hold(dir, names) do
    File.mkdir_p!(secrets(dir))
    for name <- names, do: File.write!(Path.join(secrets(dir), name), "held-#{name}")
  end

  defp write_env(dir), do: File.write!(env_file(dir), "OLD=value\n")

  @tag scenario: "deployment/FR-212/S1"
  @tag subject: "deployment/FR-212/S1"
  test "the environment without a marked secret refuses and writes nothing", %{tmp_dir: dir} do
    write_env(dir)

    {output, status} = converge(dir)

    refute status == 0, output
    assert output =~ "#{env_file(dir)} but no SANDBOX_CREDENTIAL_KEY, PLATFORM_DB_PASSWORD in"
    assert output =~ "escrow"
    assert output =~ "restore page"
    assert held(dir) == []
    assert File.read!(env_file(dir)) == "OLD=value\n"
  end

  @tag scenario: "deployment/FR-212/S1"
  @tag subject: "deployment/FR-212/S1"
  test "the refusal names only the marked secret that is missing", %{tmp_dir: dir} do
    write_env(dir)
    hold(dir, ["PLATFORM_DB_PASSWORD"])

    {output, status} = converge(dir)

    refute status == 0, output
    assert output =~ "but no SANDBOX_CREDENTIAL_KEY in"
    assert held(dir) == ["PLATFORM_DB_PASSWORD"]
  end

  @tag scenario: "deployment/FR-212/S2"
  @tag subject: "deployment/FR-212/S2"
  test "a renamed file is adopted and counts as held", %{tmp_dir: dir} do
    write_env(dir)
    hold(dir, ["OLD_SANDBOX_KEY", "PLATFORM_DB_PASSWORD"])

    {output, status} =
      converge(dir, renames: [%{old: "OLD_SANDBOX_KEY", new: "SANDBOX_CREDENTIAL_KEY"}])

    assert status == 0, output
    assert File.read!(Path.join(secrets(dir), "SANDBOX_CREDENTIAL_KEY")) == "held-OLD_SANDBOX_KEY"
  end

  @tag scenario: "deployment/FR-212/S3"
  @tag subject: "deployment/FR-212/S3"
  test "a missing unmarked secret is generated beside held marked ones", %{tmp_dir: dir} do
    write_env(dir)
    hold(dir, @marked)

    {output, status} = converge(dir)

    assert status == 0, output
    assert held(dir) == Enum.sort(@marked ++ @unmarked)
    for name <- @marked, do: assert(File.read!(Path.join(secrets(dir), name)) == "held-#{name}")
    assert File.read!(Path.join(secrets(dir), "SECRET_KEY_BASE")) == "new"
  end

  @tag scenario: "deployment/FR-212/S3"
  @tag subject: "deployment/FR-212/S3"
  test "a row marked false with no file generates where the environment exists", %{tmp_dir: dir} do
    write_env(dir)
    hold(dir, @marked)

    {output, status} =
      converge(dir,
        rows: [%{name: "OPTED_OUT", irreplaceable: false, gen: "printf new", owner: "nobody"}]
      )

    assert status == 0, output
    assert File.read!(Path.join(secrets(dir), "OPTED_OUT")) == "new"
  end

  @tag scenario: "deployment/FR-212/S4"
  @tag subject: "deployment/FR-212/S4"
  test "a fresh host, with no environment and no secret, generates every row", %{tmp_dir: dir} do
    {output, status} = converge(dir)

    assert status == 0, output
    assert held(dir) == Enum.sort(@marked ++ @unmarked)
  end

  @tag scenario: "deployment/FR-212/S5"
  @tag subject: "deployment/FR-212/S5"
  test "a check does not refuse and writes nothing", %{tmp_dir: dir} do
    write_env(dir)

    {output, status} = converge(dir, flags: ["--check"])

    assert status == 0, output
    assert held(dir) == []
    assert File.read!(env_file(dir)) == "OLD=value\n"
  end

  @tag scenario: "deployment/FR-212/S6"
  @tag subject: "deployment/FR-212/S6"
  test "a restore, whose own seed wrote the environment, does not refuse here", %{tmp_dir: dir} do
    write_env(dir)

    {output, status} = converge(dir, restore: true)

    assert status == 0, output
    assert held(dir) == Enum.sort(@marked ++ @unmarked)
  end

  @tag scenario: "deployment/FR-278/S1"
  test "a product whose table names none of the framework secrets still gets them", %{
    tmp_dir: dir
  } do
    {output, status} = converge(dir, table: [], framework: :default)

    assert status == 0, output

    assert held(dir) ==
             ~w(GARAGE_RPC_SECRET LAGRANGE_SECRET_KEY OBJECTS_ACCESS_KEY_ID OBJECTS_SECRET_ACCESS_KEY OBJECTS_VOLUME_KEY PLATFORM_DB_PASSWORD RELEASE_COOKIE SECRET_KEY_BASE)

    assert File.read!(Path.join(secrets(dir), "OBJECTS_ACCESS_KEY_ID")) =~ ~r/^GK[0-9a-f]{24}$/
  end

  @tag scenario: "deployment/FR-278/S2"
  test "a product row named like a framework secret replaces the framework row", %{tmp_dir: dir} do
    {output, status} = converge(dir, framework: :default)

    assert status == 0, output
    assert File.read!(Path.join(secrets(dir), "SECRET_KEY_BASE")) == "new"
    assert "GARAGE_RPC_SECRET" in held(dir)
  end
end
