# protects: a loop row's `runtime` is built into one directory per row, in place, the watch pointed at it only after a green compile;
# the build is made by the host's own mix, never by the shim on PATH, beside a push in flight in the mirror;
# a row's own owner keys reach a loop config of its own that only its unit reads
defmodule LagrangeHost.LoopHostRowLoopTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @unit "lagrange-loop-resher.service"

  @bins %{
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do shift; done
shift
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
echo "shim $*" >> "$STUB_LOG"
exit 75
|,
    "mix-real" => ~S|#!/bin/sh
echo "mix $* LAGRANGE_PATH=$LAGRANGE_PATH MIX_BUILD_ROOT=$MIX_BUILD_ROOT" >> "$STUB_LOG"
[ -f "$STUB_FAIL" ] && exit 1
[ "$1" = compile ] && mkdir -p "$MIX_BUILD_ROOT"
exit 0
|
  }

  defp converge(dir, row, files) do
    bin = write_bins(dir, @bins)
    {uid, 0} = System.cmd("id", ["-u"])
    {gid, 0} = System.cmd("id", ["-g"])
    home = Path.join(dir, "home")
    File.mkdir_p!(Path.join(home, ".config/lagrange"))
    File.mkdir_p!(Path.join(dir, "checkout"))

    play(
      dir,
      %{
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_acct" => %{"name" => user(), "slots" => 6},
        "lagrange_acct_home" => home,
        "lagrange_acct_uid" => String.trim(uid),
        "lagrange_acct_gid" => String.trim(gid),
        "lagrange_acct_claude" => [],
        "lagrange_loop_database_socket_dir" => "/var/run/postgresql",
        "lagrange_repo" => row,
        "lagrange_repo_name" => "resher",
        "lagrange_repo_unit" => @unit,
        "lagrange_repo_path" => Path.join(dir, "checkout"),
        "lagrange_repo_git" => %{"stat" => %{"exists" => true}},
        "lagrange_loop_runtime_source" => Path.join(dir, "srv/lagrange.git"),
        "lagrange_loop_mix_real" => Path.join(bin, "mix-real"),
        "lagrange_hex_deps_get" => Path.join(dir, "none"),
        "lagrange_hex_cache_dir" => Path.join(dir, "hex")
      },
      files,
      [{"STUB_LOG", Path.join(dir, "log")}, {"STUB_FAIL", Path.join(dir, "fail")}]
    )
  end

  defp dropin(dir, name), do: Path.join([dir, "home/.config/systemd/user/#{@unit}.d", name])

  defp commit(dir, text) do
    work = Path.join(dir, "work")
    File.mkdir_p!(work)

    if not File.exists?(Path.join(work, ".git")),
      do: git(~w(init -q --initial-branch=main), cd: work)

    File.write!(Path.join(work, "f"), text)
    git(~w(add f), cd: work)
    git(~w(commit -q -m #{text}), cd: work)
    git(~w(rev-parse HEAD), cd: work)
  end

  defp mirror(dir) do
    mirror = Path.join(dir, "srv/lagrange.git")
    File.mkdir_p!(Path.dirname(mirror))
    if not File.exists?(mirror), do: git(~w(init -q --bare --initial-branch=main #{mirror}))
    git(~w(push -q #{mirror} main), cd: Path.join(dir, "work"))
  end

  test "a row's slots land in a loop config of its own that its unit reads", %{tmp_dir: dir} do
    {out, 0} = converge(dir, %{"name" => "resher", "slots" => 20}, ~w(repo_profile.yml))
    file = Path.join(dir, "home/.config/lagrange/loop-resher.exs")

    assert File.read!(file) =~ ~r/^  slots: 20,$/m
    refute File.read!(file) =~ "slots: 6"

    assert File.read!(dropin(dir, "70-row-profile.conf")) =~
             "Environment=LAGRANGE_LOOP_HOST=#{file}\n"

    {again, 0} = converge(dir, %{"name" => "resher", "slots" => 20}, ~w(repo_profile.yml))
    assert again =~ "changed=0", out <> again
  end

  test "a row without owner keys keeps reading loop_host.exs and leaves no file", %{tmp_dir: dir} do
    {_, 0} = converge(dir, %{"name" => "resher", "slots" => 20}, ~w(repo_profile.yml))
    {_, 0} = converge(dir, %{"name" => "resher"}, ~w(repo_profile.yml))

    refute File.exists?(Path.join(dir, "home/.config/lagrange/loop-resher.exs"))
    refute File.exists?(dropin(dir, "70-row-profile.conf"))
  end

  test "a runtime ref is built once into the row's directory and moved in place", %{tmp_dir: dir} do
    row = %{"name" => "resher", "runtime" => "main"}
    first = commit(dir, "one")
    mirror(dir)
    incoming = Path.join(dir, "srv/lagrange.git/objects/tmp_objdir-incoming-x")
    File.mkdir_p!(incoming)
    File.chmod!(incoming, 0o000)
    on_exit(fn -> File.chmod(incoming, 0o755) end)

    {out, 0} = converge(dir, row, ~w(repo_runtime.yml))
    runtime = Path.join(dir, "home/.local/share/lagrange/resher")
    assert File.read!(Path.join(runtime, "built")) |> String.trim() == first, out

    assert File.read!(dropin(dir, "60-resher-runtime.conf")) =~
             "Environment=LAGRANGE_PATH=#{runtime}/src\nEnvironment=MIX_BUILD_ROOT=#{runtime}/_build\n"

    {again, 0} = converge(dir, row, ~w(repo_runtime.yml))
    assert again =~ "changed=0", again

    File.write!(Path.join(runtime, "_build/keep"), "x")
    second = commit(dir, "two")
    mirror(dir)

    {moved, 0} = converge(dir, row, ~w(repo_runtime.yml))
    assert moved =~ "changed=1", moved
    assert File.read!(Path.join(runtime, "built")) |> String.trim() == second
    assert File.exists?(Path.join(runtime, "_build/keep"))

    log = File.read!(Path.join(dir, "log"))
    refute log =~ "shim", log

    assert log =~
             "mix compile LAGRANGE_PATH=#{runtime}/src MIX_BUILD_ROOT=#{runtime}/_build"
  end

  test "a compile that fails leaves the watch's runtime and the built mark where they were", %{
    tmp_dir: dir
  } do
    row = %{"name" => "resher", "runtime" => "main"}
    first = commit(dir, "one")
    mirror(dir)
    {_, 0} = converge(dir, row, ~w(repo_runtime.yml))

    commit(dir, "two")
    mirror(dir)
    File.write!(Path.join(dir, "fail"), "")
    {out, 0} = converge(dir, row, ~w(repo_runtime.yml))

    assert out =~ "did not build"

    assert File.read!(Path.join(dir, "home/.local/share/lagrange/resher/built")) |> String.trim() ==
             first

    assert File.exists?(dropin(dir, "60-resher-runtime.conf"))
  end
end
