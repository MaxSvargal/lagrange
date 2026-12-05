# protects: before its first step the host prepush derives the gate records by one baseline drop and starts no real agent turn (coding-loop/FR-1972/S3), proves that tree, writes the patch and the tree beside the exit file and records the pass under the proved tree, so importing it with the patch commits the records alone on SHA (coding-loop/FR-389/S1, S2); PREPUSH_DERIVE=0 writes nothing
defmodule LagrangeHost.LoopHostPrepushDeriveTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.expand("../priv/ansible/roles/loop_host/files/lagrange-prepush", __DIR__)
  @records for c <- ~w(a b c), do: "openspec/changes/#{c}/rehearsal.txt"
  @baseline "packages/pkg/surface.baseline"

  # The agent CLI: one line per turn, a trap (coding-loop/FR-1972). The `mix`
  # of the clone: a rehearsal would be one turn that rewrites each record, the
  # baseline drop removes the row that no longer holds, and the gate passes.
  @bins %{
    "claude" => ~S|#!/bin/sh
echo "cli turn $*" >> "$STUB_LOG"
|,
    "mix" => ~S|#!/bin/sh
echo "mix $*" >> "$STUB_LOG"
case "$*" in
  "lagrange.loop rehearse --stale")
    claude -p rehearse
    for f in openspec/changes/*/rehearsal.txt; do echo "tree: proved" > "$f"; done ;;
  "lagrange.loop rehearse "*)
    claude -p "rehearse $4"
    echo "tree: proved" > "openspec/changes/$4/rehearsal.txt" ;;
  "gatehouse.surface --drop-stale")
    grep -v "Pkg.called" packages/pkg/surface.baseline > packages/pkg/surface.baseline.new
    mv packages/pkg/surface.baseline.new packages/pkg/surface.baseline ;;
esac
exit 0
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do shift; done
exec "$@"
|,
    "lagrange-verdict" => "#!/bin/sh\nexit 0\n",
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
exec "$@"
|,
    # The stub `systemd-run` runs the unit to its end, so no unit is ever active.
    "systemctl" => ~S|#!/bin/sh
[ "$2" = is-active ] && exit 3
exit 0
|
  }

  defp git(args, dir) do
    {out, 0} =
      System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | args],
        cd: dir,
        stderr_to_stdout: true,
        env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_SYSTEM", "/dev/null"}]
      )

    String.trim(out)
  end

  defp put(dir, rel, text) do
    File.mkdir_p!(Path.dirname(Path.join(dir, rel)))
    File.write!(Path.join(dir, rel), text)
  end

  # A lane at SHA on the mirror, with three records of an older lib tree and a
  # baseline row `dead Pkg.called/0` that no longer holds, and the host's
  # prepush clone of that mirror.
  setup %{tmp_dir: dir} = ctx do
    lane = Path.join(dir, "lane")
    mirror = Path.join(dir, "mirror.git")
    File.mkdir_p!(lane)
    git(~w(init -q -b lane), lane)
    put(lane, ".gitignore", "_build/\ndeps/\n")

    put(
      lane,
      ".gatehouse.exs",
      ~s([bookkeeping: [kinds: [package_surface: ["**/surface.baseline"]]]]\n)
    )

    for rel <- @records, do: put(lane, rel, "tree: old\n")
    put(lane, @baseline, Map.get(ctx, :baseline, "dead Pkg.called/0\ndead Pkg.kept/0\n"))
    git(~w(add -A), lane)
    git(~w(commit -q -m base), lane)
    sha = git(~w(rev-parse HEAD), lane)
    git(~w(clone -q --bare #{lane} #{mirror}), dir)

    clone = Path.join(dir, "clone")
    git(~w(clone -q #{mirror} #{clone}), dir)
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    logs = Path.join(dir, "logs")

    put(dir, "prepush.env", """
    PREPUSH_CLONE=#{clone}
    PREPUSH_LOGS=#{logs}
    PREPUSH_AS=#{Path.join(bin, "lagrange-as")}
    PREPUSH_DOCKER_HOST=unix:///nowhere
    PREPUSH_VERDICT=#{Path.join(bin, "lagrange-verdict")}
    """)

    %{lane: lane, clone: clone, logs: logs, bin: bin, sha: sha, short: String.slice(sha, 0, 8)}
  end

  defp prepush(%{tmp_dir: dir, bin: bin, sha: sha}, extra \\ []) do
    System.cmd("bash", [@script, "lane", sha],
      stderr_to_stdout: true,
      env:
        [
          {"LAGRANGE_PREPUSH_CONF", Path.join(dir, "prepush.env")},
          {"LAGRANGE_PREPUSH_LOADAVG", Path.join(dir, "no-such-loadavg")},
          {"HOME", dir},
          {"STUB_LOG", Path.join(dir, "log")},
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "T"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "T"},
          {"GIT_COMMITTER_EMAIL", "t@t"},
          {"PATH", bin <> ":" <> System.get_env("PATH")}
        ] ++ extra
    )
  end

  defp calls(dir, prefix) do
    case File.read(Path.join(dir, "log")) do
      {:ok, text} ->
        text |> String.split("\n", trim: true) |> Enum.filter(&String.starts_with?(&1, prefix))

      _ ->
        []
    end
  end

  @tag scenario: ["coding-loop/FR-1972/S3", "coding-loop/FR-389/S1"]
  test "the derive starts no agent turn, and the dropped rows travel with the pass", ctx do
    %{tmp_dir: dir, lane: lane, clone: clone, logs: logs, sha: sha, short: short} = ctx
    {out, 0} = prepush(ctx)

    assert File.read!(Path.join(logs, "prepush-#{short}.exit")) |> String.trim() == "0", out
    assert calls(dir, "cli turn") == [], out
    refute Enum.any?(calls(dir, "mix"), &(&1 =~ "rehearse")), out
    patch = Path.join(logs, "prepush-#{short}.records.patch")
    tree = Path.join(logs, "prepush-#{short}.tree") |> File.read!() |> String.trim()

    for rel <- @records, do: assert(File.read!(Path.join(clone, rel)) == "tree: old\n")

    gate = Enum.find_index(calls(dir, "mix"), &(&1 =~ ~r/^mix (prepush|gatehouse.run)/))
    derive = Enum.find_index(calls(dir, "mix"), &(&1 == "mix gatehouse.surface --drop-stale"))
    assert derive && gate && derive < gate, out
    assert File.read!(Path.join(clone, "_build/prepush.passed")) =~ "prepush\t#{sha}\t#{tree}\n"

    remote = %{target: "host", path: clone}
    runner = fn "host", path -> File.read(path) end

    assert {:ok, _} =
             Gatehouse.PassImport.import_pass("prepush", sha, remote, lane,
               runner: runner,
               patch: patch
             )

    new = git(~w(rev-parse HEAD), lane)
    assert git(~w(rev-parse HEAD^), lane) == sha
    assert git(~w(rev-parse HEAD^{tree}), lane) == tree
    assert git(~w(diff --name-only HEAD^ HEAD), lane) == @baseline
    assert git(~w[log -1 --format=%(trailers:key=Records-For,valueonly)], lane) == sha
    assert Gatehouse.Gates.passed?(:prepush, new, lane)
  end

  @tag scenario: "coding-loop/FR-389/S2"
  test "a stale baseline row is dropped before the steps, and no other row changes", ctx do
    %{logs: logs, short: short} = ctx
    {out, 0} = prepush(ctx)

    patch = File.read!(Path.join(logs, "prepush-#{short}.records.patch"))
    baseline = patch |> String.split("diff --git") |> Enum.find(&(&1 =~ @baseline))
    assert baseline =~ "\n-dead Pkg.called/0\n", out
    assert baseline =~ "\n dead Pkg.kept/0\n", out
    refute baseline =~ ~r/^\+(?!\+\+)/m
  end

  test "with PREPUSH_DERIVE=0 nothing is derived and the gate runs on SHA", ctx do
    %{tmp_dir: dir, logs: logs, short: short, clone: clone} = ctx
    File.write!(Path.join(dir, "prepush.env"), "PREPUSH_DERIVE=0\n", [:append])
    {out, 0} = prepush(ctx)

    assert calls(dir, "cli turn") == [], out
    refute File.exists?(Path.join(logs, "prepush-#{short}.records.patch"))
    refute File.exists?(Path.join(logs, "prepush-#{short}.tree"))
    assert git(~w(status --porcelain), clone) == ""
  end
end
