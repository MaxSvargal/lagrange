defmodule LagrangeHost.LoopHostLoopVolumeTest do
  @moduledoc """
  The loop root's `_loop` on a sparse XFS image with reflink, off by default, and
  `lagrange-loop-volume`, which moves each directory of `_loop` and each pool under
  `_loop/slots` onto it on its own while no process uses it, bind-mounts it back, and
  mounts the volume at `_loop` once every piece has moved.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @image Path.join(LagrangeHost.package_roles(), "storage/tasks/image.yml")
  @helper Path.join(@role, "files/lagrange-loop-volume")

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  # findmnt answers for the paths listed in `mounted`, mount --bind adds its target there,
  # rsync logs its arguments and copies its last argument but one into its last, systemctl
  # logs, and the processes live under `proc`.
  defp host(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub(bin, "findmnt", ~S(grep -qxF -- "$4" "$STUB_DIR/mounted" 2>/dev/null) <> "\n")
    stub(bin, "mount", ~S(echo "$3" >> "$STUB_DIR/mounted") <> "\n")
    stub(bin, "systemctl", ~S(echo "$*" >> "$STUB_DIR/systemctl.log") <> "\n")

    stub(bin, "rsync", ~S"""
    echo "$*" >> "$STUB_DIR/rsync.log"
    for a; do src=$dst; dst=$a; done
    mkdir -p "$dst"
    case "$*" in *--exclude*) ;; *) cp -Rp "$src". "$dst" ;; esac
    """)

    root = Path.join(dir, "home/loop/loops/_loop")
    vol = Path.join(dir, "var/lib/lagrange/loop-volume")
    File.mkdir_p!(vol)

    for {rel, file} <- [
          {"warm/seed", "a.beam"},
          {"gates", "run.log"},
          {"slots/lagrange-1/1/_build", "b.beam"},
          {"slots/reelsberry-2/1", "c.beam"}
        ] do
      File.mkdir_p!(Path.join(root, rel))
      File.write!(Path.join([root, rel, file]), rel)
    end

    fstab = Path.join(dir, "fstab")
    File.write!(fstab, "/srv/a.img /srv/a ext4 loop 0 0\n")
    File.write!(Path.join(dir, "mounted"), vol <> "\n")
    File.mkdir_p!(Path.join(dir, "proc/1/fd"))
    File.ln_s!("/", Path.join(dir, "proc/1/cwd"))
    %{dir: dir, bin: bin, root: root, vol: vol, fstab: fstab}
  end

  defp run(host, phase) do
    System.cmd(@helper, [phase, host.root, host.vol],
      stderr_to_stdout: true,
      env: [
        {"STUB_DIR", host.dir},
        {"PATH", host.bin <> ":/usr/bin:/bin"},
        {"LAGRANGE_LOOP_VOLUME_FSTAB", host.fstab},
        {"LAGRANGE_LOOP_VOLUME_PROC", Path.join(host.dir, "proc")}
      ]
    )
  end

  defp process(host, pid, comm, link, target) do
    dir = Path.join([host.dir, "proc", pid])
    File.mkdir_p!(Path.join(dir, "fd"))
    File.write!(Path.join(dir, "comm"), comm <> "\n")
    File.ln_s!(target, Path.join(dir, link))
  end

  defp mounted(host), do: host.dir |> Path.join("mounted") |> File.read!() |> String.split()

  test "with nothing in use, each piece moves and is mounted back, then the volume at the root",
       %{tmp_dir: dir} do
    host = host(dir)

    assert {out, 0} = run(host, "move")

    for rel <- ["gates", "warm", "slots/lagrange-1", "slots/reelsberry-2"] do
      assert out =~ "changed: #{host.root}/#{rel} moved to #{host.vol}/#{rel} and mounted back"
      assert Path.join(host.root, rel) in mounted(host)
    end

    assert out =~ "changed: #{host.vol} mounted at #{host.root}"
    assert List.last(mounted(host)) == host.root
    assert File.read!(Path.join(host.vol, "warm/seed/a.beam")) == "warm/seed"
    assert File.read!(Path.join(host.vol, "slots/lagrange-1/1/_build/b.beam")) =~ "_build"
    assert File.dir?(Path.join(host.root, "slots/lagrange-1"))

    assert Path.wildcard(Path.join([host.root, "**", ".*.loop-volume-old"]), match_dot: true) ==
             []

    assert File.read!(host.fstab) ==
             "/srv/a.img /srv/a ext4 loop 0 0\n#{host.vol} #{host.root} none bind 0 0\n"

    rsync = File.read!(Path.join(dir, "rsync.log"))
    assert rsync =~ "-aHAX --numeric-ids --delete -- #{host.root}/warm/ #{host.vol}/warm/"
    assert rsync =~ "-aAX --numeric-ids --exclude=* -- #{host.root}/slots/ #{host.vol}/slots/"
    assert rsync =~ "-aHAX --numeric-ids -xx -- #{host.root}/ #{host.vol}/"
    assert File.read!(Path.join(dir, "systemctl.log")) == "daemon-reload\n"
  end

  test "a piece a process uses stays and is named, the rest move, and a later run moves it",
       %{tmp_dir: dir} do
    host = host(dir)
    reelsberry = Path.join(host.root, "slots/reelsberry-2")
    process(host, "4242", "beam.smp", "cwd", Path.join(reelsberry, "1"))
    process(host, "88", "sh", "cwd", "/tmp")

    File.write!(
      Path.join([dir, "proc/88/maps"]),
      "7f00-7f10 r-xp 00000000 08:01 12   #{host.root}/gates/nif.so\n"
    )

    assert {out, 0} = run(host, "move")
    assert out =~ "left: #{reelsberry} is in use by 4242 (beam.smp)"
    assert out =~ "left: #{host.root}/gates is in use by 88 (sh)"
    assert out =~ "changed: #{host.root}/warm moved to"
    refute out =~ "mounted at #{host.root}\n"
    refute host.root in mounted(host)
    refute reelsberry in mounted(host)
    assert File.read!(Path.join(reelsberry, "1/c.beam")) == "slots/reelsberry-2/1"
    assert File.read!(host.fstab) =~ "#{host.vol}/warm #{host.root}/warm none bind 0 0\n"
    refute File.read!(host.fstab) =~ "#{host.vol} #{host.root} none"

    File.rm_rf!(Path.join(dir, "proc/4242"))
    File.rm_rf!(Path.join(dir, "proc/88"))
    assert {out, 0} = run(host, "move")
    assert out =~ "changed: #{reelsberry} moved to"
    assert out =~ "changed: #{host.root}/gates moved to"
    refute out =~ "#{host.root}/warm moved"
    assert List.last(mounted(host)) == host.root
    refute File.read!(host.fstab) =~ "#{host.root}/warm"
  end

  test "an open file under a piece keeps it where it is", %{tmp_dir: dir} do
    host = host(dir)
    process(host, "77", "cp", "cwd", "/")
    File.ln_s!(Path.join(host.root, "warm/seed/a.beam"), Path.join(dir, "proc/77/fd/5"))

    assert {out, 0} = run(host, "move")
    assert out =~ "left: #{host.root}/warm is in use by 77 (cp)"
    assert File.read!(Path.join(host.root, "warm/seed/a.beam")) == "warm/seed"
  end

  test "a piece larger than the room on the volume stays", %{tmp_dir: dir} do
    host = host(dir)

    stub(host.bin, "df", ~S"""
    echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
    echo "/dev/loop9 4194304 0 1048576 0% $1"
    """)

    assert {out, 0} = run(host, "move")
    assert out =~ "left: #{host.root}/warm needs 2 G with headroom and #{host.vol} has 1 G free"
    refute File.exists?(Path.join(dir, "rsync.log"))
    assert mounted(host) == [host.vol]
  end

  test "plan names every move and the final mount and changes nothing", %{tmp_dir: dir} do
    host = host(dir)
    File.write!(Path.join(dir, "mounted"), "")

    assert {out, 0} = run(host, "plan")
    assert out =~ "changed: would move #{host.root}/warm to #{host.vol}/warm"

    assert out =~
             "changed: would move #{host.root}/slots/lagrange-1 to #{host.vol}/slots/lagrange-1"

    assert out =~ "changed: would mount #{host.vol} at #{host.root}"
    refute File.exists?(Path.join(dir, "rsync.log"))
    refute File.exists?(Path.join(dir, "systemctl.log"))
    assert File.read!(host.fstab) == "/srv/a.img /srv/a ext4 loop 0 0\n"
    assert File.read!(Path.join(host.root, "warm/seed/a.beam")) == "warm/seed"
  end

  test "move stops while the volume is not mounted", %{tmp_dir: dir} do
    host = host(dir)
    File.write!(Path.join(dir, "mounted"), "")

    assert {out, 3} = run(host, "move")
    assert out =~ "#{host.vol} is not mounted"
    assert File.read!(Path.join(host.root, "warm/seed/a.beam")) == "warm/seed"
  end

  test "a root the volume is mounted at moves nothing", %{tmp_dir: dir} do
    host = host(dir)
    File.write!(Path.join(dir, "mounted"), host.vol <> "\n" <> host.root <> "\n")

    assert {"", 0} = run(host, "move")
    refute File.exists?(Path.join(dir, "rsync.log"))
  end

  test "a move cut short between setting the piece aside and mounting it is finished",
       %{tmp_dir: dir} do
    host = host(dir)
    warm = Path.join(host.root, "warm")
    File.mkdir_p!(Path.join(host.vol, "warm/seed"))
    File.write!(Path.join(host.vol, "warm/seed/a.beam"), "warm/seed")
    File.rename!(warm, Path.join(host.root, ".warm.loop-volume-old"))

    assert {out, 0} = run(host, "move")
    assert out =~ "changed: #{host.vol}/warm mounted at #{warm}"
    assert File.dir?(warm)
    refute File.exists?(Path.join(host.root, ".warm.loop-volume-old"))
    refute File.read!(Path.join(dir, "rsync.log")) =~ "#{host.root}/warm/ "
  end

  test "the role mounts a sparse XFS image with reflink beside the loop root, off by default" do
    defaults = YamlElixir.read_from_file!(Path.join(@role, "defaults/main.yml"))
    assert defaults["lagrange_loop_volume"] == false
    assert defaults["lagrange_loop_volume_gb"] == ""

    main = YamlElixir.read_from_file!(Path.join(@role, "tasks/main.yml"))
    names = Enum.map(main, & &1["name"])

    at =
      Enum.find_index(
        main,
        &(get_in(&1, ["ansible.builtin.include_tasks", "file"]) == "loop_volume.yml")
      )

    assert at < Enum.find_index(names, &(&1 == "The loop owner's profile, checkouts and setup"))
    assert main |> Enum.at(at) |> Map.fetch!("when") =~ "lagrange_loop_volume | bool"

    tasks = YamlElixir.read_from_file!(Path.join(@role, "tasks/loop_volume.yml"))
    [image] = Enum.filter(tasks, & &1["ansible.builtin.include_role"])
    assert image["ansible.builtin.include_role"]["name"] == "storage"
    assert image["ansible.builtin.include_role"]["tasks_from"] == "image"
    img = image["vars"]["lagrange_img"]
    assert img["fstype"] == "xfs"
    assert img["mkfs"] =~ "mkfs.xfs"
    assert img["mkfs"] =~ "-m reflink=1"
    assert img["sparse"] == true
    assert img["owner"] == "{{ lagrange_loop_owner.name }}"
    assert img["size_gb"] =~ "lagrange_loop_volume_gb"

    assert img["root"] == "{{ lagrange_loop_volume_dir }}"

    [move] = Enum.filter(tasks, & &1["ansible.builtin.script"])
    assert move["check_mode"] == false

    assert move["ansible.builtin.script"]["cmd"] =~
             "lagrange-loop-volume {{ 'plan' if ansible_check_mode else 'move' }}"

    assert Enum.find_index(tasks, & &1["ansible.builtin.include_role"]) <
             Enum.find_index(tasks, & &1["ansible.builtin.script"])
  end

  test "the storage image formats, mounts and grows by the filesystem it names" do
    tasks = YamlElixir.read_from_file!(@image)
    text = File.read!(@image)

    format = Enum.find(tasks, &(&1["name"] == "Format a new image"))
    assert format["ansible.builtin.command"] =~ "lagrange_img.mkfs | default('mkfs.ext4 -q -F')"
    assert format["when"] == "lagrange_image_made is changed"

    for task <- tasks,
        args = task["ansible.posix.mount"],
        do: assert(args["fstype"] == "{{ lagrange_img.fstype | default('ext4') }}")

    assert text =~ "'truncate -s' if lagrange_img.sparse | default(false) else 'fallocate -l'"

    assert text =~
             "'xfs_growfs ' ~ lagrange_img.root if lagrange_img.fstype | default('ext4') == 'xfs'"
  end
end
