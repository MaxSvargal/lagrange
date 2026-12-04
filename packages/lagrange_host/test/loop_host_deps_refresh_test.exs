# protects: lagrange-deps-refresh moves the mirror's main one commit holding the moved locks on a green proof, keeps the refresh on deps/refresh-YYYY-MM-DD naming the red or the moved main otherwise, and proves nothing when no lock moved (deployment/FR-1498/S1, S2, S3)
defmodule LagrangeHost.LoopHostDepsRefreshTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @refresh Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-deps-refresh")

  @bins %{
    "mix" => ~S"""
    #!/bin/sh
    echo "mix $* in $(basename "$(pwd)")" >> "$STUB/calls"
    [ -e "$STUB/newer" ] && printf '%%{"dep": "1.2.0"}\n' > mix.lock
    exit 0
    """,
    "npm" => ~S"""
    #!/bin/sh
    echo "npm $* in $(basename "$(pwd)")" >> "$STUB/calls"
    """,
    "lagrange-prepush" => ~S"""
    #!/bin/sh
    echo "prepush $*" >> "$STUB/calls"
    case "$1" in
      --wait)
        [ "$(cat "$STUB/mode")" = red ] || exit 0
        echo "prepush $2 failed with 1; log $STUB/prepush-$2.log"
        exit 1 ;;
    esac
    if [ "$(cat "$STUB/mode")" = moves ]; then
      m="$STUB/srv/git/demo.git"
      c="$(echo meanwhile | git -c user.name=s -c user.email=s@s --git-dir="$m" commit-tree "main^{tree}" -p main)"
      git --git-dir="$m" update-ref refs/heads/main "$c"
    fi
    echo "unit lagrange-prepush-${3%"${3#????????}"}"
    """,
    "lagrange-verdict" => ~S"""
    #!/bin/sh
    echo "verdict $*" >> "$STUB/calls"
    """
  }

  @git_env [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_SYSTEM", "/dev/null"}]

  defp git(args, opts \\ []) do
    {out, 0} =
      System.cmd("git", args,
        stderr_to_stdout: true,
        env:
          @git_env ++
            [
              {"GIT_AUTHOR_NAME", "t"},
              {"GIT_AUTHOR_EMAIL", "t@t"},
              {"GIT_COMMITTER_NAME", "t"},
              {"GIT_COMMITTER_EMAIL", "t@t"}
            ],
        cd: opts[:cd] || "."
      )

    String.trim(out)
  end

  defp seed(dir, mode) do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.dirname(mirror))
    git(~w(init --bare --initial-branch=main #{mirror}))
    git(~w(init --initial-branch=main #{work}))

    for {name, body} <- [
          {"mix.exs", "defmodule Demo.MixProject do\nend\n"},
          {"mix.lock", ~s|%{"dep": "1.0.0"}\n|},
          {"assets/package.json", "{}\n"},
          {"assets/package-lock.json", "{}\n"}
        ] do
      File.mkdir_p!(Path.dirname(Path.join(work, name)))
      File.write!(Path.join(work, name), body)
    end

    git(~w(add .), cd: work)
    git(~w(commit -m first), cd: work)
    git(~w(push #{mirror} main), cd: work)

    for {name, body} <- @bins do
      path = Path.join([dir, "bin", name])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
      File.chmod!(path, 0o755)
    end

    File.write!(Path.join(dir, "mode"), Atom.to_string(mode))
    if mode != :current, do: File.touch!(Path.join(dir, "newer"))
    {mirror, git(~w(rev-parse main), cd: work)}
  end

  defp refresh(dir, mirror) do
    bin = Path.join(dir, "bin")

    System.cmd(@refresh, [mirror, Path.join(bin, "lagrange-prepush"), "demo"],
      stderr_to_stdout: true,
      env:
        @git_env ++
          [
            {"STUB", dir},
            {"PATH", bin <> ":" <> System.get_env("PATH")},
            {"XDG_STATE_HOME", Path.join(dir, "state")},
            {"LAGRANGE_VERDICT", Path.join(bin, "lagrange-verdict")}
          ]
    )
  end

  defp ref(mirror, name) do
    case System.cmd("git", ~w(--git-dir #{mirror} rev-parse -q --verify refs/heads/#{name}),
           stderr_to_stdout: true
         ) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp outcome(mirror),
    do:
      mirror
      |> Path.join("lagrange-deps-refresh")
      |> File.read!()
      |> String.trim_trailing("\n")
      |> String.split("\t")

  defp calls(dir), do: dir |> Path.join("calls") |> File.read!() |> String.split("\n", trim: true)

  defp branch, do: "deps/refresh-" <> Date.to_iso8601(Date.utc_today())

  defp assert_refresh_of(mirror, commit, tip) do
    assert git(~w(--git-dir #{mirror} rev-parse #{commit}^)) == tip
    assert git(~w(--git-dir #{mirror} diff --name-only #{tip} #{commit})) == "mix.lock"

    assert git(~w(--git-dir #{mirror} show #{commit}:mix.lock)) ==
             ~s|%{"dep": "1.2.0"}|
  end

  describe "deployment/FR-1498/S1" do
    @describetag scenario: "deployment/FR-1498/S1"

    test "a green refresh moves main one commit holding the moved lock and names it landed",
         %{tmp_dir: dir} do
      {mirror, tip} = seed(dir, :green)

      {out, 0} = refresh(dir, mirror)

      main = ref(mirror, "main")
      assert_refresh_of(mirror, main, tip)
      assert outcome(mirror) == [main, "landed"], out
      assert ref(mirror, branch()) == nil

      calls = calls(dir)
      assert "mix deps.update --all in repo" in calls
      assert "npm update in assets" in calls
      assert "prepush demo #{branch()} #{main}" in calls
      assert "prepush --wait #{String.slice(main, 0, 8)}" in calls

      assert Enum.any?(
               calls,
               &(&1 =~ ~r/^verdict end deps-refresh #{main} \S+ 0 repo=demo note=landed$/)
             )
    end
  end

  describe "deployment/FR-1498/S2" do
    @describetag scenario: "deployment/FR-1498/S2"

    test "a red proof leaves main and keeps the refresh on the day's branch, naming the red",
         %{tmp_dir: dir} do
      {mirror, tip} = seed(dir, :red)

      {out, code} = refresh(dir, mirror)

      assert code != 0, out
      assert ref(mirror, "main") == tip
      commit = ref(mirror, branch())
      assert_refresh_of(mirror, commit, tip)
      short = String.slice(commit, 0, 8)

      assert outcome(mirror) == [
               commit,
               "branch #{branch()}, red: #{dir}/prepush-#{short}.log"
             ],
             out

      assert Enum.any?(
               calls(dir),
               &(&1 =~ ~r/^verdict end deps-refresh #{commit} \S+ 1 repo=demo failed=prepush log=/)
             )
    end

    test "a green proof over a main that moved meanwhile keeps the refresh on the day's branch, naming the moved main",
         %{tmp_dir: dir} do
      {mirror, tip} = seed(dir, :moves)

      {out, 0} = refresh(dir, mirror)

      moved = ref(mirror, "main")
      assert git(~w(--git-dir #{mirror} rev-parse #{moved}^)) == tip
      commit = ref(mirror, branch())
      assert_refresh_of(mirror, commit, tip)
      assert outcome(mirror) == [commit, "branch #{branch()}, main moved to #{moved}"], out
    end
  end

  describe "deployment/FR-1498/S3" do
    @describetag scenario: "deployment/FR-1498/S3"

    test "locks that are current run no prepush and write unchanged", %{tmp_dir: dir} do
      {mirror, tip} = seed(dir, :current)

      {out, 0} = refresh(dir, mirror)

      assert outcome(mirror) == [tip, "unchanged"], out
      assert ref(mirror, "main") == tip
      assert ref(mirror, branch()) == nil
      calls = calls(dir)
      assert "mix deps.update --all in repo" in calls
      refute Enum.any?(calls, &String.starts_with?(&1, "prepush"))

      assert Enum.any?(
               calls,
               &(&1 =~ ~r/^verdict end deps-refresh #{tip} \S+ 0 repo=demo note=unchanged$/)
             )
    end
  end
end
