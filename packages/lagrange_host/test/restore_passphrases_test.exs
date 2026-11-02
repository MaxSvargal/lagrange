defmodule LagrangeHost.RestorePassphrasesTest do
  @moduledoc "`deployment/FR-201`: a restore refuses to generate a backup passphrase."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @role Path.join(LagrangeHost.package_roles(), "backups")
  @passphrases ~w(PGBACKREST_CIPHER_PASS RESTIC_PASSWORD RCLONE_CRYPT_PASSWORD RCLONE_CRYPT_SALT)
  @access_keys ~w(BACKUP_ACCESS_KEY_ID BACKUP_SECRET_ACCESS_KEY)

  defp tasks_up_to_generation do
    @role
    |> Path.join("tasks/secrets.yml")
    |> YamlElixir.read_from_file!()
    |> Enum.take_while(&(&1["name"] != "The backup secret files and values, read once"))
    |> JSON.encode!()
  end

  defp converge(dir, restore) do
    secrets = secrets(dir)
    bin = Path.join(dir, "bin")
    File.mkdir_p!(secrets)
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

    vars =
      JSON.encode!(%{
        lagrange_product: "demo",
        lagrange_restore: restore,
        lagrange_secrets_dir: secrets
      })

    System.cmd(
      "uvx",
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local -e) ++
        [vars, "play.yml"],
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

  defp hold(dir, names) do
    File.mkdir_p!(secrets(dir))
    for name <- names, do: File.write!(Path.join(secrets(dir), name), "held-#{name}")
  end

  @tag scenario: "deployment/FR-201/S1"
  @tag subject: "deployment/FR-201/S1"
  test "a restore missing passphrases fails naming them and writes nothing", %{tmp_dir: dir} do
    {output, status} = converge(dir, true)

    refute status == 0, output
    for name <- @passphrases, do: assert(output =~ name)
    assert output =~ "cannot read the old copies"
    assert File.ls!(secrets(dir)) == []
  end

  @tag scenario: "deployment/FR-201/S1"
  @tag subject: "deployment/FR-201/S1"
  test "a restore names only the passphrase that is missing", %{tmp_dir: dir} do
    hold(dir, @passphrases -- ["RESTIC_PASSWORD"])

    {output, status} = converge(dir, true)

    refute status == 0, output
    assert output =~ "no RESTIC_PASSWORD"
    refute output =~ "PGBACKREST_CIPHER_PASS"
    assert Enum.sort(File.ls!(secrets(dir))) == Enum.sort(@passphrases -- ["RESTIC_PASSWORD"])
  end

  @tag scenario: "deployment/FR-201/S2"
  @tag subject: "deployment/FR-201/S2"
  test "a restore holding its passphrases generates the access keys alone", %{tmp_dir: dir} do
    hold(dir, @passphrases)

    {output, status} = converge(dir, true)

    assert status == 0, output
    assert Enum.sort(File.ls!(secrets(dir))) == Enum.sort(@passphrases ++ @access_keys)
    for name <- @passphrases, do: assert(File.read!(Path.join(secrets(dir), name)) =~ "held-")
  end

  @tag scenario: "deployment/FR-201/S3"
  @tag subject: "deployment/FR-201/S3"
  test "a converge that is not a restore generates every secret", %{tmp_dir: dir} do
    {output, status} = converge(dir, false)

    assert status == 0, output
    assert Enum.sort(File.ls!(secrets(dir))) == Enum.sort(@passphrases ++ @access_keys)
  end
end
