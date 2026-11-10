defmodule LagrangeHost.StorageImageFstabTest do
  @moduledoc """
  `deployment/FR-006/S3`: a storage image's fstab line asks for no fsck pass, so systemd's
  fstab generator has no file to refuse to check, and a host with the old line gets it
  corrected without its mount being rewritten. The role's own mount tasks run with the
  pinned ansible-core and `ansible.posix` against an fstab in a temporary directory;
  mounting needs root, so each task only writes its line.
  """
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-006/S3"

  @ansible Path.join(LagrangeHost.priv(), "ansible")
  @pins Path.join(@ansible, "tools.pin")
  @image Path.join(LagrangeHost.package_roles(), "storage/tasks/image.yml")

  @src "/var/lib/shop/tenants.img"
  @root "/var/lib/shop/tenants"
  @opts "loop,nodev,nosuid,defaults"

  setup_all do
    install = fn args ->
      {out, status} =
        LagrangeHost.LocalPlay.cmd(
          args,
          cd: @ansible,
          stderr_to_stdout: true
        )

      if status != 0, do: IO.puts(out)
      status
    end

    LagrangeHost.Tools.ensure_dir(%{pin: @pins}, @ansible, @ansible, install: install)
    :ok
  end

  defp mount_tasks(fstab) do
    @image
    |> YamlElixir.read_from_file!()
    |> Enum.filter(& &1["ansible.posix.mount"])
    |> Enum.map(fn task ->
      update_in(
        task["ansible.posix.mount"],
        &Map.merge(&1, %{"state" => "present", "fstab" => fstab})
      )
    end)
    |> JSON.encode!()
  end

  defp converge(dir, fstab) do
    File.write!(Path.join(dir, "tasks.yml"), mount_tasks(fstab))

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      vars:
        lagrange_img: {image: #{@src}, root: #{@root}, opts: "#{@opts}"}
      tasks:
        - ansible.builtin.import_tasks: tasks.yml
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"ANSIBLE_COLLECTIONS_PATH", Path.join(@ansible, ".collections")},
        {"PYTHONDONTWRITEBYTECODE", "1"}
      ]
    )
  end

  defp fields(fstab) do
    fstab
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&String.split/1)
    |> Enum.filter(&match?([@src | _], &1))
  end

  defp changed(out) do
    [_, n] = Regex.run(~r/localhost\s+: ok=\d+\s+changed=(\d+)/, out)
    String.to_integer(n)
  end

  test "a new host's line asks for no fsck pass", %{tmp_dir: dir} do
    fstab = Path.join(dir, "fstab")
    File.write!(fstab, "")

    {out, status} = converge(dir, fstab)

    assert status == 0, out
    assert [[@src, @root, "ext4", @opts, _dump, "0"]] = fields(fstab)
  end

  test "a host with a line that asks for a check gets it corrected once, by the line task alone",
       %{tmp_dir: dir} do
    fstab = Path.join(dir, "fstab")
    File.write!(fstab, "UUID=root / ext4 defaults 0 1\n#{@src} #{@root} ext4 #{@opts} 0 2\n")

    {out, status} = converge(dir, fstab)

    assert status == 0, out
    assert changed(out) == 1
    assert [[@src, @root, "ext4", @opts, _dump, "0"]] = fields(fstab)
    assert File.read!(fstab) =~ "UUID=root / ext4 defaults 0 1\n"

    {out, status} = converge(dir, fstab)

    assert status == 0, out
    assert changed(out) == 0
  end
end
