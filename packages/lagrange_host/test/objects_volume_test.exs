defmodule LagrangeHost.ObjectsVolumeTest do
  @moduledoc "`deployment/FR-1577`: Garage's home is on an encrypted volume keyed by an escrowed secret."
  use ExUnit.Case, async: false

  @moduletag :local_play
  @moduletag :linux_host
  @moduletag :cryptsetup
  @moduletag :root

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @objects Path.join(LagrangeHost.package_roles(), "objects")
  @accounts Path.join(LagrangeHost.package_roles(), "accounts")
  @marker "lagrange-fr-1577-object-bytes"

  # Packages, units and handlers belong to a real host; the volume steps run as written.
  @host_only ~w(ansible.builtin.apt ansible.builtin.systemd_service ansible.builtin.template ansible.builtin.meta)

  setup %{tmp_dir: dir} do
    name = "lgt" <> Base.encode16(:crypto.strong_rand_bytes(4), case: :lower)
    File.mkdir_p!(secrets(dir))

    on_exit(fn ->
      System.cmd("umount", [home(dir)], stderr_to_stdout: true)
      System.cmd("cryptsetup", ["close", name], stderr_to_stdout: true)
    end)

    %{name: name}
  end

  defp secrets(dir), do: Path.join(dir, "secrets")
  defp home(dir), do: Path.join(dir, "garage")
  defp backing(dir), do: Path.join(dir, "garage.luks")
  defp key(dir), do: Path.join(secrets(dir), "OBJECTS_VOLUME_KEY")
  defp env_file(dir), do: Path.join(dir, "demo.env")

  defp core do
    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))
    core
  end

  defp play(dir, file, defaults, tasks, vars) do
    File.write!(Path.join(dir, "#{file}.tasks.yml"), JSON.encode!(tasks))

    File.write!(Path.join(dir, "#{file}.yml"), """
    - hosts: localhost
      gather_facts: false
      vars_files:
        - #{defaults}/defaults/main.yml
      tasks:
        - ansible.builtin.import_tasks: #{file}.tasks.yml
    """)

    bin = stub_chown(dir)

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core()} ansible-playbook -i localhost, -c local -e) ++
        [JSON.encode!(vars), "#{file}.yml"],
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp stub_chown(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "chown"), "#!/bin/sh\nexit 0\n")
    File.chmod!(Path.join(bin, "chown"), 0o755)
    bin
  end

  defp converge_volume(dir, name, unlock \\ "auto") do
    tasks =
      @objects
      |> Path.join("tasks/volume.yml")
      |> YamlElixir.read_from_file!()
      |> Enum.reject(fn task -> Enum.any?(@host_only, &Map.has_key?(task, &1)) end)

    play(dir, "volume", @objects, tasks, %{
      lagrange_product: "demo",
      lagrange_secrets_dir: secrets(dir),
      lagrange_garage_home: home(dir),
      lagrange_objects_volume_file: backing(dir),
      lagrange_objects_volume_size: "64M",
      lagrange_objects_volume_name: name,
      lagrange_objects_volume_unlock: unlock,
      lagrange_objects_crypttab: Path.join(dir, "crypttab")
    })
  end

  # The secret steps up to generation, with the framework's own rows (`deployment/FR-212`).
  defp converge_secrets(dir) do
    tasks =
      @accounts
      |> Path.join("tasks/secrets.yml")
      |> YamlElixir.read_from_file!()
      |> Enum.take_while(&(&1["name"] != "The secret files, read once"))
      |> Enum.reject(& &1["ansible.builtin.file"])

    play(dir, "secrets", @accounts, tasks, %{
      lagrange_product: "demo",
      lagrange_restore: false,
      lagrange_secrets_dir: secrets(dir),
      lagrange_restore_env_file: env_file(dir),
      lagrange_generated_secrets: [],
      lagrange_env_renames: [],
      lagrange_product_accounts: %{serve: %{name: "root"}}
    })
  end

  defp device_under(path) do
    {source, 0} = System.cmd("findmnt", ["-n", "-o", "SOURCE", "--mountpoint", path])
    {type, 0} = System.cmd("lsblk", ["-n", "-d", "-o", "TYPE", String.trim(source)])
    String.trim(type)
  end

  defp put_object(dir) do
    data = Path.join(home(dir), "data")
    File.mkdir_p!(data)
    File.write!(Path.join(data, "object"), String.duplicate(@marker, 64))
    {_, 0} = System.cmd("sync", [])
  end

  defp close(dir, name) do
    {_, 0} = System.cmd("umount", [home(dir)], stderr_to_stdout: true)
    {_, 0} = System.cmd("cryptsetup", ["close", name], stderr_to_stdout: true)
  end

  @tag scenario: "deployment/FR-1577/S1"
  test "Garage's bytes land on the crypt device and not in the clear", %{tmp_dir: dir, name: name} do
    File.write!(key(dir), :crypto.strong_rand_bytes(48) |> Base.encode64())

    {output, status} = converge_volume(dir, name)

    assert status == 0, output
    assert device_under(home(dir)) == "crypt"

    put_object(dir)

    assert File.read!(Path.join([home(dir), "data", "object"])) =~ @marker
    assert :binary.match(File.read!(backing(dir)), @marker) == :nomatch
  end

  @tag scenario: "deployment/FR-1577/S2"
  test "a plain home is refused before Garage starts", %{tmp_dir: dir, name: name} do
    File.mkdir_p!(home(dir))

    {output, status} = converge_volume(dir, name, "manual")

    refute status == 0, output
    assert output =~ "#{home(dir)} is not on an opened encrypted volume"
    assert output =~ "so Garage was not started"
    assert File.ls!(home(dir)) == []
  end

  @tag scenario: "deployment/FR-1577/S4"
  test "a home that already holds objects is kept", %{tmp_dir: dir, name: name} do
    put_object(dir)
    File.write!(key(dir), :crypto.strong_rand_bytes(48) |> Base.encode64())
    volume = Path.join(@objects, "tasks/volume.yml")

    tasks =
      @objects
      |> Path.join("tasks/host.yml")
      |> YamlElixir.read_from_file!()
      |> Enum.filter(&(&1["name"] =~ ~r/Garage's home (holds|on its)|stays plain/))
      |> Enum.map(fn
        %{"ansible.builtin.import_tasks" => _} = task ->
          %{task | "ansible.builtin.import_tasks" => volume}

        task ->
          task
      end)

    {output, status} =
      play(dir, "host", @objects, tasks, %{
        lagrange_product: "demo",
        lagrange_secrets_dir: secrets(dir),
        lagrange_garage_home: home(dir),
        lagrange_objects_volume_file: backing(dir),
        lagrange_objects_volume_size: "64M",
        lagrange_objects_volume_name: name,
        lagrange_objects_crypttab: Path.join(dir, "crypttab")
      })

    assert status == 0, output
    assert output =~ "#{home(dir)} holds objects on the root filesystem"
    refute File.exists?(backing(dir))
    assert File.read!(Path.join([home(dir), "data", "object"])) =~ @marker
  end

  @tag scenario: "deployment/FR-1577/S3"
  test "a restored key opens the volume and no new key is generated", %{tmp_dir: dir, name: name} do
    {output, status} = converge_secrets(dir)
    assert status == 0, output
    escrow = File.read!(key(dir))

    {output, status} = converge_volume(dir, name)
    assert status == 0, output
    put_object(dir)
    File.write!(env_file(dir), "OLD=value\n")
    close(dir, name)

    File.rm!(key(dir))
    {output, status} = converge_secrets(dir)

    refute status == 0, output
    assert output =~ "but no OBJECTS_VOLUME_KEY in"
    refute File.exists?(key(dir))

    File.write!(key(dir), escrow)
    File.chmod!(key(dir), 0o600)
    {output, status} = converge_secrets(dir)
    assert status == 0, output
    assert File.read!(key(dir)) == escrow

    {output, status} = converge_volume(dir, name)

    assert status == 0, output
    assert device_under(home(dir)) == "crypt"
    assert File.read!(Path.join([home(dir), "data", "object"])) =~ @marker
  end
end
