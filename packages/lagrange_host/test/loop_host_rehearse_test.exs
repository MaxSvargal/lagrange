# protects: coding-loop/FR-473 the loop_host role ships `lagrange-rehearse`, which rehearses a lane's changes in a
# transient unit carrying the loop unit's `Environment` (its PATH, which holds the agent CLI) and `EnvironmentFile`
# (the CLI's sign-in), commits the record on the lane and pushes only the lane to the mirror
defmodule LagrangeHost.LoopHostRehearseTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase, only: [git: 1, git: 2]

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @script Path.join(@role, "files/lagrange-rehearse")

  # The host's tools: `systemctl --user cat` prints the loop unit, `systemd-run` starts the command in an
  # environment of its own, as a transient unit does: the user manager's PATH and HOME, then each `-p`
  # `Environment=` and `EnvironmentFile=` line, and nothing of the caller's.
  @host_bins %{
    "systemctl" => ~S"""
    #!/bin/sh
    case "$2" in
      cat) cat "$STUB_UNIT" ;;
      *) exit 1 ;;
    esac
    """,
    "systemd-run" => ~S"""
    #!/bin/bash
    props=()
    while [ $# -gt 0 ]; do
      case "$1" in
        -p) props+=("$2"); shift 2 ;;
        --working-directory=*) wd=${1#--working-directory=}; shift ;;
        --*) shift ;;
        *) break ;;
      esac
    done
    envs=(HOME="$HOME" PATH=/usr/bin:/bin)
    for p in ${props[@]+"${props[@]}"}; do
      case "$p" in
        EnvironmentFile=*)
          f=${p#EnvironmentFile=}; f=${f#-}
          if [ -r "$f" ]; then
            while IFS= read -r l; do case "$l" in ''|'#'*) ;; *) envs+=("${l//\"/}") ;; esac; done < "$f"
          fi ;;
        Environment=*) v=${p#Environment=}; v=${v#\"}; envs+=("${v%\"}") ;;
      esac
    done
    cd "$wd" && exec env -i "${envs[@]}" "$@"
    """
  }

  # The agent CLI's side of `mix`, on the loop unit's PATH only: a rehearsal needs the sign-in from the
  # environment file, and writes each change's record; STUB_FAIL in that file makes it not converge.
  # With ~/two-runs present a rehearsal marks itself busy, notes an overlap when the other run is busy,
  # and stays busy until a run's log says it waits for the clone (at most ten seconds).
  @mix ~S"""
  #!/bin/sh
  case "$1" in
    deps.get) exit 0 ;;
    lagrange.loop)
      [ -n "$CLAUDE_CODE_OAUTH_TOKEN" ] || { echo "agent CLI not signed in: export CLAUDE_CODE_OAUTH_TOKEN"; exit 1; }
      [ -z "$STUB_FAIL" ] || { echo "the rehearsal turn did not converge"; exit 1; }
      if [ -e "$HOME/two-runs" ]; then
        [ ! -e "$HOME/busy" ] || echo "$*" >> "$HOME/overlap"
        touch "$HOME/busy"
        i=0
        until grep -qs "waiting for rehearsal clone lock" "$HOME"/loops/logs/*.log || [ "$i" -ge 100 ]; do
          sleep 0.1; i=$((i + 1))
        done
        rm -f "$HOME/busy"
      fi
      shift 2
      for c in "$@"; do
        d="openspec/changes/$c"; [ -d "$d" ] || d=$(ls -d openspec/changes/archive/*-"$c" | tail -n 1)
        printf 'tree: t\noutcome: converged\n' > "$d/rehearsal.txt"
      done
      echo "rehearsed $*" ;;
  esac
  """

  defp bins!(dir, name, bins) do
    bin = Path.join(dir, name)
    File.mkdir_p!(bin)

    for {file, body} <- bins do
      File.write!(Path.join(bin, file), body)
      File.chmod!(Path.join(bin, file), 0o755)
    end

    bin
  end

  # A mirror with `main` and a lane holding change `c`, the role's settings for it, and the loop unit:
  # `unit` lists the unit's lines, as `mix lagrange.loop setup` writes them with the row's drop-in.
  defp host!(dir, opts \\ []) do
    home = Path.join(dir, "home")
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    git(~w(init -q --bare --initial-branch=main #{mirror}))
    git(~w(init -q --initial-branch=main #{work}))
    File.write!(Path.join(work, "README"), "demo\n")
    git(~w(add README), cd: work)
    git(~w(commit -q -m base), cd: work)
    git(~w(checkout -q -b lane/x), cd: work)

    change =
      if opts[:archived], do: "openspec/changes/archive/2026-01-02-c", else: "openspec/changes/c"

    File.mkdir_p!(Path.join(work, change))
    File.write!(Path.join(work, change <> "/tasks.md"), "- [ ] 1.1 Do\n")
    git(~w(add openspec), cd: work)
    git(~w(commit -q -m lane), cd: work)
    git(["push", "-q", mirror, "main", "lane/x"], cd: work)

    loop_bin = bins!(dir, "loop-bin", %{"mix" => @mix})
    env_file = Path.join(home, ".config/lagrange/loop.env")
    File.mkdir_p!(Path.dirname(env_file))

    File.write!(
      env_file,
      ~s(CLAUDE_CODE_OAUTH_TOKEN="token"\n) <> if(opts[:fail], do: ~s(STUB_FAIL="1"\n), else: "")
    )

    unit_lines =
      Keyword.get(opts, :unit, [
        ~s(Environment="MIX_ENV=dev"),
        ~s(Environment="PATH=#{loop_bin}:/usr/bin:/bin"),
        "EnvironmentFile=-#{env_file}"
      ])

    unit = Path.join(dir, "lagrange-loop-demo.service")

    File.write!(
      unit,
      Enum.join(["[Service]", "ExecStart=mix lagrange.loop run" | unit_lines], "\n") <> "\n"
    )

    # Quoted as the role's template quotes them: the test's paths hold an apostrophe.
    File.write!(Path.join(home, ".config/lagrange/rehearse-demo.env"), """
    REHEARSE_REPO=demo
    REHEARSE_MIRROR=#{sh_quote(mirror)}
    REHEARSE_CLONE=#{sh_quote(Path.join(home, "rehearse/demo"))}
    REHEARSE_LOGS=#{sh_quote(Path.join(home, "loops/logs"))}
    REHEARSE_UNIT=lagrange-loop-demo.service
    """)

    %{home: home, mirror: mirror, unit: unit, bin: bins!(dir, "host-bin", @host_bins)}
  end

  defp sh_quote(value), do: "'" <> String.replace(value, "'", ~S('\'')) <> "'"

  defp rehearse(host, args) do
    System.cmd(@script, args,
      stderr_to_stdout: true,
      env: [
        {"HOME", host.home},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_UNIT", host.unit},
        {"LAGRANGE_REHEARSE_POLL", "0"},
        {"PATH", host.bin <> ":/usr/bin:/bin"}
      ]
    )
  end

  defp ref(host, name), do: git(["--git-dir", host.mirror, "rev-parse", "refs/heads/" <> name])

  test "a lane is rehearsed in the loop unit's environment and gains one commit of the record", %{
    tmp_dir: dir
  } do
    host = host!(dir)
    {main, lane} = {ref(host, "main"), ref(host, "lane/x")}

    {out, code} = rehearse(host, ~w(demo lane/x c))

    assert code == 0, out
    assert out =~ "rehearsed c"
    head = ref(host, "lane/x")
    assert out =~ "commit #{head}"
    assert git(["--git-dir", host.mirror, "rev-parse", head <> "^"]) == lane

    assert git(["--git-dir", host.mirror, "diff", "--name-only", lane, head]) ==
             "openspec/changes/c/rehearsal.txt"

    assert git(["--git-dir", host.mirror, "log", "-1", "--format=%B", head]) =~ "Change: c"
    assert ref(host, "main") == main

    assert git(["--git-dir", host.mirror, "for-each-ref", "--format=%(refname)"]) ==
             "refs/heads/lane/x\nrefs/heads/main"
  end

  # guards: the commit added only the open change's path, so an archived change's record was
  # written, never staged, and the run named the lane's old head as the record's commit
  test "an archived change's record is committed from its archive directory", %{tmp_dir: dir} do
    host = host!(dir, archived: true)
    lane = ref(host, "lane/x")

    {out, code} = rehearse(host, ~w(demo lane/x c))

    assert code == 0, out
    head = ref(host, "lane/x")
    refute head == lane

    assert git(["--git-dir", host.mirror, "diff", "--name-only", lane, head]) ==
             "openspec/changes/archive/2026-01-02-c/rehearsal.txt"
  end

  # protects: coding-loop/FR-1912/S1
  # guards: two runs started a second apart checked out their lanes in the one clone, the second
  # switching the tree under the first, and both failed "no change directory"
  @tag :flock
  test "two rehearsals of one clone run one after the other", %{tmp_dir: dir} do
    host = host!(dir)
    work = Path.join(dir, "work")
    git(~w(checkout -q -b lane/y main), cd: work)
    File.mkdir_p!(Path.join(work, "openspec/changes/d"))
    File.write!(Path.join(work, "openspec/changes/d/tasks.md"), "- [ ] 1.1 Do\n")
    git(~w(add openspec), cd: work)
    git(~w(commit -q -m lane-y), cd: work)
    git(["push", "-q", host.mirror, "lane/y"], cd: work)
    {x, y} = {ref(host, "lane/x"), ref(host, "lane/y")}
    git(["clone", "-q", host.mirror, Path.join(host.home, "rehearse/demo")])
    File.write!(Path.join(host.home, "two-runs"), "")

    [{out_x, code_x}, {out_y, code_y}] =
      [~w(demo lane/x c), ~w(demo lane/y d)]
      |> Enum.map(fn args -> Task.async(fn -> rehearse(host, args) end) end)
      |> Task.await_many(60_000)

    assert {code_x, code_y} == {0, 0}, out_x <> out_y
    refute File.exists?(Path.join(host.home, "overlap"))

    assert git(["--git-dir", host.mirror, "diff", "--name-only", x, ref(host, "lane/x")]) ==
             "openspec/changes/c/rehearsal.txt"

    assert git(["--git-dir", host.mirror, "diff", "--name-only", y, ref(host, "lane/y")]) ==
             "openspec/changes/d/rehearsal.txt"

    waits =
      for id <- [x, y],
          File.read!(Path.join(host.home, "loops/logs/rehearse-#{String.slice(id, 0, 8)}.log")) =~
            "waiting for rehearsal clone lock",
          do: id

    assert length(waits) == 1
  end

  test "a rehearsal that does not converge pushes nothing and exits with its status", %{
    tmp_dir: dir
  } do
    host = host!(dir, fail: true)
    {main, lane} = {ref(host, "main"), ref(host, "lane/x")}

    {out, code} = rehearse(host, ~w(demo lane/x c))

    assert code == 1
    assert out =~ "did not converge"
    assert ref(host, "lane/x") == lane
    assert ref(host, "main") == main
  end

  test "a loop unit whose Environment sets no PATH is refused, starting nothing", %{tmp_dir: dir} do
    host =
      host!(dir, unit: ["EnvironmentFile=-#{Path.join(dir, "home/.config/lagrange/loop.env")}"])

    {out, code} = rehearse(host, ~w(demo lane/x c))

    assert code == 2
    assert out =~ "lagrange-loop-demo.service sets no PATH"
    refute File.exists?(Path.join(dir, "home/loops/logs"))
  end

  test "main is no lane to rehearse on", %{tmp_dir: dir} do
    host = host!(dir)

    {out, code} = rehearse(host, ~w(demo main c))

    assert code == 2
    assert out =~ "a rehearsal commits on a lane"
  end

  test "the role installs the file and writes its settings for each loop row" do
    checkouts = File.read!(Path.join(@role, "tasks/checkouts.yml"))
    assert checkouts =~ "src: lagrange-rehearse"
    assert checkouts =~ ~s(dest: "{{ lagrange_loop_rehearse }}")

    repo = File.read!(Path.join(@role, "tasks/repo.yml"))
    assert repo =~ "src: rehearse.env.j2"
    assert repo =~ "rehearse-{{ lagrange_repo_name }}.env"

    template = File.read!(Path.join(@role, "templates/rehearse.env.j2"))

    for key <- ~w(REHEARSE_REPO REHEARSE_MIRROR REHEARSE_CLONE REHEARSE_LOGS REHEARSE_UNIT),
        do: assert(template =~ key <> "=")

    assert Bitwise.band(File.stat!(@script).mode, 0o111) != 0
  end
end
