defmodule LagrangeHost.LoopHostSelfConvergeMemoryTest do
  # protects: deployment/FR-12292 a self converge waits, for a bounded time and saying so, while the host has less free
  # memory than its bound, then plays the newest request
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [git: 1, git: 2, write_bins: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @helper Path.join(@role, "files/lagrange-self-converge")
  @paths "packages/lagrange_host/priv/ansible/converge.paths"

  # Each sleep of the wait lands the newer request and, from the second on, frees the memory when told to.
  @bins %{
    "uvx" => "#!/bin/sh\necho \"$*\" >> \"$STUB_DIR/plays\"\n",
    "sleep" => ~S"""
    #!/bin/sh
    echo "$1" >> "$STUB_DIR/sleeps"
    [ ! -f "$STUB_DIR/newer" ] || mv "$STUB_DIR/newer" "$STUB_DIR/state/request/sha"
    [ -z "$STUB_FREES" ] || [ "$(wc -l < "$STUB_DIR/sleeps")" -lt 2 ] || cp "$STUB_DIR/freed" "$STUB_DIR/meminfo"
    """
  }

  defp meminfo(mb), do: "MemTotal:       67108864 kB\nMemAvailable:   #{mb * 1024} kB\n"

  defp commit(work, text) do
    path = "packages/lagrange_host/priv/ansible/roles/loop_host/files/wrapper"
    File.mkdir_p!(Path.dirname(Path.join(work, path)))
    File.write!(Path.join(work, path), text)
    git(~w(add -A), cd: work)
    git(~w(commit -q -m c), cd: work)
    git(~w(rev-parse HEAD), cd: work)
  end

  setup %{tmp_dir: dir} do
    write_bins(dir, @bins)
    mirror = Path.join(dir, "demo.git")
    work = Path.join(dir, "work")
    git(~w(init -q --bare --initial-branch=main #{mirror}))
    git(~w(init -q --initial-branch=main #{work}))
    File.mkdir_p!(Path.dirname(Path.join(work, @paths)))
    File.write!(Path.join(work, @paths), "packages/lagrange_host/priv/ansible/roles\n")
    [base, first, newest] = for text <- ~w(one two three), do: commit(work, text)
    git(~w(push -q #{mirror} main), cd: work)

    File.mkdir_p!(Path.join(dir, "kit/ansible"))
    File.write!(Path.join(dir, "kit/ansible/tools.pin"), "ANSIBLE_CORE=9.9.9\n")
    File.mkdir_p!(Path.join(dir, "state/request"))
    File.write!(Path.join(dir, "source"), "commit #{base}\nref x\n")
    File.write!(Path.join(dir, "state/request/sha"), first <> "\n")
    File.write!(Path.join(dir, "freed"), meminfo(9000))
    %{mirror: mirror, first: first, newest: newest}
  end

  defp run(dir, mirror, mb, env) do
    File.write!(Path.join(dir, "meminfo"), meminfo(mb))

    System.cmd("bash", [@helper, mirror, "demo"],
      stderr_to_stdout: true,
      env:
        [
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_SELF_CONVERGE_KIT", Path.join(dir, "kit")},
          {"LAGRANGE_SELF_CONVERGE_STATE", Path.join(dir, "state")},
          {"LAGRANGE_SELF_CONVERGE_MEMINFO", Path.join(dir, "meminfo")},
          {"LAGRANGE_SELF_CONVERGE_FREE_MB", "4096"},
          {"LAGRANGE_SOURCE_FILE", Path.join(dir, "source")},
          {"LAGRANGE_VERDICT", Path.join(dir, "absent")},
          {"STUB_DIR", dir}
        ] ++ env
    )
  end

  defp lines(dir, name) do
    case File.read(Path.join(dir, name)) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  @tag scenario: "deployment/FR-12292/S1"
  test "S1 the converge waits until memory is free and plays the newest request", ctx do
    dir = ctx.tmp_dir
    File.write!(Path.join(dir, "newer"), ctx.newest <> "\n")

    assert {out, 0} = run(dir, ctx.mirror, 1000, [{"STUB_FREES", "1"}])

    assert length(lines(dir, "sleeps")) == 2
    assert [play] = lines(dir, "plays")
    assert play =~ ctx.newest
    assert out =~ "1000 MB of memory free, under 4096 MB; the converge waits up to 900 s\n"
    assert out =~ ~r/^9000 MB of memory free after \d+ s; the converge goes on$/m
  end

  @tag scenario: "deployment/FR-12292/S2"
  test "S2 a host that stays short converges once the longest wait is over", ctx do
    assert {out, 0} =
             run(ctx.tmp_dir, ctx.mirror, 1000, [{"LAGRANGE_SELF_CONVERGE_WAIT_S", "0"}])

    assert [play] = lines(ctx.tmp_dir, "plays")
    assert play =~ ctx.first
    assert lines(ctx.tmp_dir, "sleeps") == []

    assert out =~
             ~r/^still 1000 MB of memory free after \d+ s, under 4096 MB; the converge goes on$/m
  end

  test "a host with room, and one whose memory does not read, converge at once", ctx do
    assert {out, 0} = run(ctx.tmp_dir, ctx.mirror, 9000, [])
    refute out =~ "memory"
    assert lines(ctx.tmp_dir, "sleeps") == []

    File.write!(Path.join(ctx.tmp_dir, "state/request/sha"), ctx.newest <> "\n")
    absent = [{"LAGRANGE_SELF_CONVERGE_MEMINFO", Path.join(ctx.tmp_dir, "absent")}]
    assert {_, 0} = run(ctx.tmp_dir, ctx.mirror, 1000, absent)
    assert length(lines(ctx.tmp_dir, "plays")) == 2
    assert lines(ctx.tmp_dir, "sleeps") == []
  end

  test "the unit names the bound and the longest wait, under its own time limit" do
    {:ok, defaults} = YamlElixir.read_from_file(Path.join(@role, "defaults/main.yml"))
    unit = File.read!(Path.join(@role, "templates/lagrange-self-converge.service.j2"))

    for {name, var} <- [FREE_MB: "free_mb", WAIT_S: "wait_s"],
        do:
          assert(
            unit =~
              "Environment=LAGRANGE_SELF_CONVERGE_#{name}={{ lagrange_loop_self_converge_#{var} }}\n"
          )

    assert defaults["lagrange_loop_self_converge_free_mb"] == 4096
    assert defaults["lagrange_loop_self_converge_wait_s"] == 900
    assert unit =~ "TimeoutStartSec=2h\n"
  end
end
