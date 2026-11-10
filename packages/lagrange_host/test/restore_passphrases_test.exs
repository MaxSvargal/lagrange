defmodule LagrangeHost.RestorePassphrasesTest do
  @moduledoc """
  `deployment/FR-201` and `deployment/FR-211`: a restore, or a host that holds backups, refuses
  to generate a backup passphrase.
  """
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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

  defp converge(dir, restore, flags \\ []) do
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
        lagrange_secrets_dir: secrets,
        lagrange_backup_pgbackrest_conf: Path.join(dir, "pgbackrest.conf"),
        lagrange_backup_restic_env: Path.join(dir, "restic.env"),
        lagrange_backup_rclone_env: Path.join(dir, "rclone.env")
      })

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local -e) ++
        [vars, "play.yml"] ++ flags,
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

  defp render(dir, file), do: File.write!(Path.join(dir, file), "old value in #{file}")

  defp assert_refused(dir, {output, status}, file, names, held) do
    refute status == 0, output
    assert output =~ "#{Path.join(dir, file)} but no #{Enum.join(names, ", ")} in"
    assert output =~ "escrow"
    assert output =~ "restore page"
    assert Enum.sort(File.ls!(secrets(dir))) == Enum.sort(held)
    assert File.read!(Path.join(dir, file)) == "old value in #{file}"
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
    assert output =~ "this restore has no RESTIC_PASSWORD. A new value"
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

  for {file, names} <- [
        {"pgbackrest.conf", ~w(PGBACKREST_CIPHER_PASS)},
        {"restic.env", ~w(RESTIC_PASSWORD)},
        {"rclone.env", ~w(RCLONE_CRYPT_PASSWORD RCLONE_CRYPT_SALT)}
      ] do
    @tag scenario: "deployment/FR-211/S1"
    @tag subject: "deployment/FR-211/S1"
    test "#{file} without its secret refuses and overwrites nothing", %{tmp_dir: dir} do
      held = @passphrases -- unquote(names)
      hold(dir, held)
      render(dir, unquote(file))

      assert_refused(dir, converge(dir, false), unquote(file), unquote(names), held)
    end
  end

  @tag scenario: "deployment/FR-211/S1"
  @tag subject: "deployment/FR-211/S1"
  test "the refusal names only the secret that is missing", %{tmp_dir: dir} do
    held = @passphrases -- ["RCLONE_CRYPT_SALT"]
    hold(dir, held)
    render(dir, "rclone.env")

    assert_refused(dir, converge(dir, false), "rclone.env", ["RCLONE_CRYPT_SALT"], held)
  end

  @tag scenario: "deployment/FR-211/S2"
  @tag subject: "deployment/FR-211/S2"
  test "a host holding its passphrases generates the access keys alone", %{tmp_dir: dir} do
    hold(dir, @passphrases)
    for file <- ~w(pgbackrest.conf restic.env rclone.env), do: render(dir, file)

    {output, status} = converge(dir, false)

    assert status == 0, output
    assert Enum.sort(File.ls!(secrets(dir))) == Enum.sort(@passphrases ++ @access_keys)
    for name <- @passphrases, do: assert(File.read!(Path.join(secrets(dir), name)) =~ "held-")
  end

  @tag scenario: "deployment/FR-211/S3"
  @tag subject: "deployment/FR-211/S3"
  test "a fresh host, where neither exists, generates every secret", %{tmp_dir: dir} do
    {output, status} = converge(dir, false)

    assert status == 0, output
    assert Enum.sort(File.ls!(secrets(dir))) == Enum.sort(@passphrases ++ @access_keys)
  end

  @tag scenario: "deployment/FR-211/S3"
  @tag subject: "deployment/FR-211/S3"
  test "a secret whose own file is absent generates beside a held one", %{tmp_dir: dir} do
    hold(dir, ["PGBACKREST_CIPHER_PASS"])
    render(dir, "pgbackrest.conf")

    {output, status} = converge(dir, false)

    assert status == 0, output
    assert Enum.sort(File.ls!(secrets(dir))) == Enum.sort(@passphrases ++ @access_keys)
    assert File.read!(Path.join(secrets(dir), "PGBACKREST_CIPHER_PASS")) =~ "held-"
  end

  @tag scenario: "deployment/FR-211/S4"
  @tag subject: "deployment/FR-211/S4"
  test "a check does not refuse and writes nothing", %{tmp_dir: dir} do
    render(dir, "restic.env")

    {output, status} = converge(dir, false, ["--check"])

    assert status == 0, output
    assert File.ls!(secrets(dir)) == []
    assert File.read!(Path.join(dir, "restic.env")) == "old value in restic.env"
  end
end
