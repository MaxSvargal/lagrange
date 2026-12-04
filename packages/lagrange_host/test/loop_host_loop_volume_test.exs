defmodule LagrangeHost.LoopHostLoopVolumeTest do
  @moduledoc """
  The loop root's `_loop` on a sparse XFS image with reflink, off by default, and
  `lagrange-loop-volume`, which moves the files already there onto it only while no
  `lagrange-loop-*` unit of the owner is active.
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

  # findmnt answers for the paths listed in `mounted`, systemctl lists the units in `active`
  # (or fails while `bus_down` exists), and rsync logs its arguments and copies.
  defp host(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub(bin, "findmnt", ~S(grep -qxF -- "$4" "$STUB_DIR/mounted" 2>/dev/null) <> "\n")

    stub(bin, "systemctl", ~S"""
    [ -e "$STUB_DIR/bus_down" ] && { echo "Failed to connect to bus" >&2; exit 1; }
    echo "$*" >> "$STUB_DIR/systemctl.log"
    cat "$STUB_DIR/active" 2>/dev/null
    exit 0
    """)

    stub(bin, "rsync", ~S"""
    echo "$*" >> "$STUB_DIR/rsync.log"
    cp -Rp "$4". "$5"
    """)

    root = Path.join(dir, "home/loop/loops/_loop")
    File.mkdir_p!(Path.join(root, "slots/lagrange/_build"))
    File.write!(Path.join(root, "slots/lagrange/_build/a.beam"), "x")
    %{dir: dir, bin: bin, root: root, aside: root <> ".moving"}
  end

  defp run(host, phase) do
    System.cmd(@helper, [phase, host.root, "loop"],
      stderr_to_stdout: true,
      env: [{"STUB_DIR", host.dir}, {"PATH", host.bin <> ":/usr/bin:/bin"}]
    )
  end

  defp mount(host) do
    File.mkdir_p!(host.root)
    File.write!(Path.join(host.dir, "mounted"), host.root <> "\n")
  end

  test "with no loop unit active, the files go aside, then into the mounted volume",
       %{tmp_dir: dir} do
    host = host(dir)

    assert {out, 0} = run(host, "aside")
    assert out =~ "changed: "
    refute File.exists?(host.root)
    assert File.read!(Path.join(host.aside, "slots/lagrange/_build/a.beam")) == "x"

    assert File.read!(Path.join(dir, "systemctl.log")) =~
             "--user -M loop@ list-units --state=active --plain --no-legend lagrange-loop-*.service"

    mount(host)
    assert {out, 0} = run(host, "fill")
    assert out =~ "changed: "
    assert File.read!(Path.join(host.root, "slots/lagrange/_build/a.beam")) == "x"
    refute File.exists?(host.aside)

    assert File.read!(Path.join(dir, "rsync.log")) =~
             "-aHAX --numeric-ids -- #{host.aside}/ #{host.root}/"
  end

  test "an active loop unit stops the move and tells the operator to pause the watch",
       %{tmp_dir: dir} do
    host = host(dir)

    File.write!(
      Path.join(dir, "active"),
      "lagrange-loop-lagrange.service loaded active running x\n"
    )

    assert {out, 3} = run(host, "aside")
    assert out =~ "Pause the watch first"
    assert out =~ "systemctl --user stop lagrange-loop-lagrange.service"
    assert File.exists?(Path.join(host.root, "slots/lagrange/_build/a.beam"))
    refute File.exists?(host.aside)

    File.rename!(host.root, host.aside)
    mount(host)
    assert {out, 3} = run(host, "fill")
    assert out =~ "Pause the watch first"
    assert File.exists?(Path.join(host.aside, "slots/lagrange/_build/a.beam"))
    refute File.exists?(Path.join(dir, "rsync.log"))
  end

  test "units that cannot be read stop the move", %{tmp_dir: dir} do
    host = host(dir)
    File.touch!(Path.join(dir, "bus_down"))

    assert {out, 3} = run(host, "aside")
    assert out =~ "cannot read the loop units of loop"
    assert File.dir?(host.root)
  end

  test "a mounted or empty loop root moves nothing and asks no unit", %{tmp_dir: dir} do
    host = host(dir)
    mount(host)
    assert {"", 0} = run(host, "aside")
    assert {"", 0} = run(host, "fill")

    File.rm_rf!(host.root)
    File.mkdir_p!(host.root)
    File.rm!(Path.join(dir, "mounted"))
    assert {"", 0} = run(host, "aside")
    refute File.exists?(Path.join(dir, "systemctl.log"))
  end

  test "files set aside stay while the volume is not mounted", %{tmp_dir: dir} do
    host = host(dir)
    File.rename!(host.root, host.aside)

    assert {out, 3} = run(host, "fill")
    assert out =~ "is not mounted"
    assert File.dir?(host.aside)
  end

  test "files both in the loop root and set aside are left for the operator", %{tmp_dir: dir} do
    host = host(dir)
    File.mkdir_p!(host.aside)

    assert {out, 3} = run(host, "aside")
    assert out =~ "both"
    assert File.dir?(host.root)
  end

  test "the role mounts a sparse XFS image with reflink at the loop root, off by default" do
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

    phases =
      for t <- tasks,
          cmd = get_in(t, ["ansible.builtin.script", "cmd"]),
          do: hd(tl(String.split(cmd)))

    assert phases == ["aside", "fill"]
    order = Enum.map(tasks, &(&1["ansible.builtin.include_role"] || &1["ansible.builtin.script"]))

    assert Enum.find_index(order, &match?(%{"cmd" => "lagrange-loop-volume aside" <> _}, &1)) <
             Enum.find_index(order, &match?(%{"name" => "storage"}, &1))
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
