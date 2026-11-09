defmodule Mix.Tasks.LagrangeGen.Prewarm.LockTest do
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Mix.Tasks.LagrangeGen.Prewarm.Lock

  @committed "committed\n"
  @resolved "resolved\n"

  @stub """
  #!/bin/sh
  here="$(dirname "$0")"
  printf '%s\\n' "$@" >"$here/args"
  for a in "$@"; do
    case "$a" in *:/resolved.lock) out="${a%:/resolved.lock}" ;; esac
  done
  cat "$here/resolved" >"$out"
  cat "$here/log"
  exit "$(cat "$here/status")"
  """

  setup %{tmp_dir: dir} do
    inputs = Path.join(dir, "docker/sandbox-prewarm")
    File.mkdir_p!(inputs)
    File.write!(Path.join(inputs, "mix.exs"), "defmodule Prewarm.MixProject do\nend\n")
    File.write!(Path.join(inputs, "mix.lock"), @committed)
    File.write!(Path.join(dir, "mise.toml"), ~s([tools]\nelixir = "1.20.4-otp-29"\n))

    docker = Path.join(dir, "fake-docker")
    File.write!(docker, @stub)
    File.chmod!(docker, 0o755)

    {:ok, docker: docker, lock: Path.join(inputs, "mix.lock")}
  end

  defp resolves(dir, resolved, status, log \\ "") do
    File.write!(Path.join(dir, "resolved"), resolved)
    File.write!(Path.join(dir, "status"), "#{status}")
    File.write!(Path.join(dir, "log"), log)
  end

  @tag subject: "Mix.Tasks.LagrangeGen.Prewarm.Lock/rewritten-lock-written-back"
  test "a lock the build rewrites is written back and then accepted", %{
    tmp_dir: dir,
    docker: docker,
    lock: lock
  } do
    resolves(dir, @resolved, 1, "< committed\n> resolved\n")

    Lock.lock(dir, docker, true)
    assert File.read!(lock) == @resolved

    resolves(dir, @resolved, 0)
    Lock.lock(dir, docker, false)
    assert File.read!(lock) == @resolved
  end

  @tag subject: "Mix.Tasks.LagrangeGen.Prewarm.Lock/would-rewrite-fails-check"
  test "a lock the build would rewrite fails the check and prints the lines", %{
    tmp_dir: dir,
    docker: docker,
    lock: lock
  } do
    resolves(dir, @resolved, 1, "< committed\n> resolved\n")

    error = assert_raise Mix.Error, fn -> Lock.lock(dir, docker, false) end

    assert error.message =~ "< committed\n> resolved"
    assert File.read!(lock) == @committed
  end

  test "a build that failed writes nothing back", %{tmp_dir: dir, docker: docker, lock: lock} do
    resolves(dir, "", 1, "the prebuilt set did not build\n")

    assert_raise Mix.Error, ~r/did not build/, fn -> Lock.lock(dir, docker, true) end
    assert File.read!(lock) == @committed
  end

  test "the build runs in the elixir image the toolchain pin names", %{
    tmp_dir: dir,
    docker: docker
  } do
    resolves(dir, @committed, 0)
    Lock.lock(dir, docker, false)

    args = dir |> Path.join("args") |> File.read!() |> String.split("\n")
    assert "elixir:1.20.4-otp-29" in args
    assert "MIX_LOCK_BASE64=#{Base.encode64(@committed)}" in args
  end

  test "the build runs the hosting package's prewarm script", %{tmp_dir: dir, docker: docker} do
    resolves(dir, @committed, 0)
    Lock.lock(dir, docker, false)

    args = dir |> Path.join("args") |> File.read!() |> String.split("\n")
    [mount] = Enum.filter(args, &String.ends_with?(&1, ":/prewarm-build.sh:ro"))
    script = String.trim_trailing(mount, ":/prewarm-build.sh:ro")

    assert script =~ "lagrange_hosting/priv/ansible/roles/sandbox_prewarm/files/prewarm-build.sh"
    assert File.regular?(script)
  end

  @tag subject: "testing/FR-938/S1"
  test "--update updates the packages in the image, then writes the resolved lock", %{
    tmp_dir: dir,
    docker: docker,
    lock: lock
  } do
    resolves(dir, @resolved, 0)
    Lock.lock(dir, docker, true, ["ecto", "postgrex"])

    assert File.read!(lock) == @resolved
    args = dir |> Path.join("args") |> File.read!() |> String.split("\n")
    assert "DEPS_UPDATE=ecto postgrex" in args
    command = Enum.find(args, &(&1 =~ "prewarm-build.sh" and &1 =~ "apt-get"))
    assert command =~ ~r/mix deps.update \$DEPS_UPDATE && .*bash \/prewarm-build.sh$/
  end

  test "--update refuses a name that is not a package", %{tmp_dir: dir, docker: docker} do
    assert_raise Mix.Error, ~r/Not a package name/, fn ->
      Lock.lock(dir, docker, true, ["ecto; rm -rf /"])
    end
  end

  test "--update without --write is refused" do
    assert_raise Mix.Error, ~r/needs --write/, fn -> Lock.run(["--update", "ecto"]) end
  end
end
