# protects: the one nightly lagrange-green-full service of an account proves the main of every repository marked prepush, each in its own clone with its own settings, and a red one does not stop the next
# protects: the loop_host play installs lagrange-green and the lagrange-green-full service for a repository marked prepush, its nightly timer only on a set schedule, removes the mirror hook and the green path, service and retry timer units, and a push of main starts no proof (deployment/FR-258/S1, S5, deployment/FR-295/S3); lagrange-green proves the mirror's main tip once with `lagrange-prepush main SHA --nightly`, records the verdict in lagrange-green-full, moves green only forward on a pass and writes lagrange-green-failed on a failure (deployment/FR-258/S2 to S4, deployment/FR-295/S2 to S4)
# protects: deployment/FR-443 lagrange-green forwards a held main once green reaches it
defmodule LagrangeHost.LoopHostGreenProofTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  @bins %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
echo "${LAGRANGE_TOPOLOGY_CONTAINER:+LAGRANGE_TOPOLOGY_CONTAINER=$LAGRANGE_TOPOLOGY_CONTAINER }mix $* at $(git rev-parse HEAD 2>/dev/null)" >> "$STUB_LOG"
[ "$1" = prepush ] && [ -x "$STUB_MIX_HOOK" ] && exec "$STUB_MIX_HOOK"
[ -s "$STUB_MIX_FAIL" ] && [ "$1" = "$(cat "$STUB_MIX_FAIL")" ] && { echo "** (Mix) $1 failed"; exit 1; }
exit 0
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
echo "systemd-run" >> "$STUB_LOG"
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
case "$2" in is-active) exit 3 ;; esac
exit 0
|
  }

  @owner %{"name" => "dev1"}
  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]
  @plain [%{"name" => "demo", "branch" => "develop"}]
  @old_units ~w(lagrange-green.path lagrange-green.service lagrange-green.timer)

  defp group, do: "id" |> System.cmd(["-gn"]) |> elem(0) |> String.trim()
  defp user, do: "id" |> System.cmd(["-un"]) |> elem(0) |> String.trim()

  defp git(args, opts \\ []) do
    {out, 0} =
      System.cmd("git", args,
        stderr_to_stdout: true,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ],
        cd: opts[:cd] || "."
      )

    String.trim(out)
  end

  defp work(dir), do: Path.join(dir, "work")
  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp units(dir), do: Path.join(home(dir), ".config/systemd/user")
  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp marker(mirror), do: Path.join(mirror, "lagrange-green-failed")
  defp full(mirror), do: Path.join(mirror, "lagrange-green-full")

  defp seed_mirror(dir) do
    mirror = Path.join(dir, "srv/git/demo.git")
    File.mkdir_p!(Path.dirname(mirror))
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(init --initial-branch=develop #{work(dir)}))
    File.write!(Path.join(work(dir), "mix.lock"), "%{}\n")
    git(~w(add mix.lock), cd: work(dir))
    git(~w(commit -m first), cd: work(dir))
    git(~w(push #{mirror} develop), cd: work(dir))
    mirror
  end

  defp env(dir) do
    [
      {"HOME", home(dir)},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_HOMES", Path.join(dir, "homes")},
      {"STUB_LOG", Path.join(dir, "log")},
      {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")},
      {"STUB_MIX_HOOK", Path.join(dir, "mix_hook")},
      {"LAGRANGE_PREPUSH_POLL", "0.1"},
      {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
    ]
  end

  defp converge(dir, repos, vars \\ %{}) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "homes"))
    File.touch!(Path.join(dir, "log"))

    include = fn file ->
      %{"ansible.builtin.include_role" => %{"name" => "loop_host", "tasks_from" => file}}
    end

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars:
            %{
              "lagrange_loop_group" => group(),
              "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
              "lagrange_loop_mirror_owner" => user(),
              "lagrange_loop_key_owner" => user(),
              "lagrange_loop_mirror_root_group" => group(),
              "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
              "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
              "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
              "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
              "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
              "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
              "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
              "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
              "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
              "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
              "lagrange_loop_prepush_owner" => user(),
              "lagrange_loop_repos" => repos,
              "lagrange_loop_owner" => @owner
            }
            |> Map.merge(vars),
          tasks: [
            include.("accounts_exist.yml"),
            include.("mirrors.yml"),
            include.("checkouts.yml")
          ]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"GIT_CONFIG_SYSTEM", Path.join(dir, "gitconfig")},
        {"GIT_CONFIG_GLOBAL", Path.join(dir, "gitconfig.global")}
        | env(dir) |> Enum.reject(&(elem(&1, 0) in ~w(HOME GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM)))
      ]
    )
  end

  # Each ExecStart= command of the unit, without systemd's `-` prefix.
  defp exec_starts(dir, unit) do
    for "ExecStart=" <> command <-
          dir |> units() |> Path.join(unit) |> File.read!() |> String.split("\n"),
        do: String.trim_leading(command, "-")
  end

  defp prove(dir, mirror) do
    bin = Path.join(dir, "bin")

    System.cmd(Path.join(bin, "lagrange-green"), [mirror, Path.join(bin, "lagrange-prepush")],
      stderr_to_stdout: true,
      env: env(dir)
    )
  end

  defp push(dir, refspecs) do
    System.cmd("git", ["push", Path.join(dir, "srv/git/demo.git") | refspecs],
      cd: work(dir),
      stderr_to_stdout: true,
      env: env(dir)
    )
  end

  defp commit(dir, body) do
    File.write!(Path.join(work(dir), "mix.lock"), body)
    git(~w(commit -am next), cd: work(dir))
    git(~w(rev-parse HEAD), cd: work(dir))
  end

  defp ref(mirror, name) do
    case System.cmd(
           "git",
           ["--git-dir", mirror, "rev-parse", "-q", "--verify", "refs/heads/" <> name],
           stderr_to_stdout: true
         ) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp mix_lines(dir),
    do:
      dir
      |> Path.join("log")
      |> File.read!()
      |> String.split("\n")
      |> Enum.filter(&(&1 =~ "mix "))

  defp ready(%{tmp_dir: dir}) do
    mirror = seed_mirror(dir)
    first = git(~w(rev-parse develop), cd: mirror)
    {_, 0} = push(dir, ["develop:refs/heads/main", "develop:refs/heads/green"])
    {_, 0} = converge(dir, @marked)
    File.write!(Path.join(dir, "log"), "")
    %{mirror: mirror, first: first}
  end

  describe "deployment/FR-258/S1" do
    @describetag scenario: "deployment/FR-258/S1"

    test "the converge installs the helper, removes the proof hook and the old units, and settles",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      hook = Path.join(mirror, "hooks/post-receive")
      File.write!(hook, "#!/bin/sh\necho main > lagrange-green-request\n")
      File.mkdir_p!(Path.join(units(dir), "paths.target.wants"))
      for unit <- @old_units, do: File.write!(Path.join(units(dir), unit), "[Unit]\n")

      File.write!(Path.join(units(dir), "paths.target.wants/lagrange-green.path"), "")

      {out, 0} = converge(dir, @marked)

      assert File.exists?(Path.join(dir, "bin/lagrange-green")), out
      refute File.read!(hook) =~ "lagrange-green-request", out
      for unit <- @old_units, do: refute(File.exists?(Path.join(units(dir), unit)), unit)

      refute File.exists?(Path.join(units(dir), "paths.target.wants/lagrange-green.path"))
      assert File.exists?(Path.join(units(dir), "lagrange-green-full.service")), out

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    test "a repository not marked prepush gets no hook and no green units", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      {out, 0} = converge(dir, @plain)

      refute File.exists?(Path.join(mirror, "hooks/post-receive")), out
      refute File.exists?(Path.join(units(dir), "lagrange-green-full.service")), out
      refute File.exists?(Path.join(units(dir), "lagrange-green-full.timer")), out
    end
  end

  describe "deployment/FR-258/S5" do
    @describetag scenario: "deployment/FR-258/S5"
    setup :ready

    test "a push of main and green together, and of main alone, starts no proof",
         %{tmp_dir: dir, mirror: mirror} do
      second = commit(dir, "%{b: 1}\n")
      assert {_, 0} = push(dir, ["#{second}:refs/heads/main", "#{second}:refs/heads/green"])
      third = commit(dir, "%{c: 1}\n")
      assert {_, 0} = push(dir, ["#{third}:refs/heads/main"])

      assert File.read!(Path.join(dir, "log")) == ""
      refute File.exists?(marker(mirror))
      refute File.exists?(full(mirror))
      assert Path.wildcard(Path.join(mirror, "lagrange-green-*")) == []
    end
  end

  describe "deployment/FR-258/S2" do
    @describetag scenario: "deployment/FR-258/S2"
    setup :ready

    test "a pass moves green to a tip one commit ahead and leaves no marker",
         %{tmp_dir: dir, mirror: mirror} do
      tip = commit(dir, "%{b: 1}\n")
      {_, 0} = push(dir, ["#{tip}:refs/heads/main"])

      assert {_, 0} = prove(dir, mirror)
      assert ref(mirror, "green") == tip
      refute File.exists?(marker(mirror))
    end

    test "a proof refused because main moved while it waited proves the new tip",
         %{tmp_dir: dir, mirror: mirror} do
      tip = commit(dir, "%{b: 1}\n")
      next = commit(dir, "%{c: 1}\n")
      {_, 0} = push(dir, ["#{tip}:refs/heads/main", "#{next}:refs/heads/next"])
      hook = Path.join(dir, "mix_hook")

      File.write!(hook, """
      #!/bin/sh
      rm -f "$0"
      git --git-dir=#{mirror} update-ref refs/heads/main #{next}
      echo "** (Mix) prepush refused before its first step: the base is not the mirror's"
      exit 1
      """)

      File.chmod!(hook, 0o755)

      assert {_, 0} = prove(dir, mirror)
      assert ref(mirror, "green") == next
      assert File.read!(full(mirror)) == "#{next}\tpassed\n"
      refute File.exists?(marker(mirror))
    end
  end

  describe "deployment/FR-258/S3" do
    @describetag scenario: "deployment/FR-258/S3"
    setup :ready

    test "a failed proof leaves green and names the log; a later pass removes the marker",
         %{tmp_dir: dir, mirror: mirror, first: first} do
      tip = commit(dir, "%{b: 1}\n")
      {_, 0} = push(dir, ["#{tip}:refs/heads/main"])
      File.write!(Path.join(dir, "mix_fails"), "prepush")

      assert {_, 1} = prove(dir, mirror)
      assert ref(mirror, "green") == first

      assert File.read!(marker(mirror)) ==
               "#{tip}\t#{logs(dir)}/prepush-#{String.slice(tip, 0, 8)}.log\n"

      File.rm!(Path.join(dir, "mix_fails"))
      next = commit(dir, "%{c: 1}\n")
      {_, 0} = push(dir, ["#{next}:refs/heads/main"])

      assert {_, 0} = prove(dir, mirror)
      assert ref(mirror, "green") == next
      refute File.exists?(marker(mirror))
    end
  end

  describe "deployment/FR-258/S4" do
    @describetag scenario: "deployment/FR-258/S4"
    setup :ready

    test "a green that is not an ancestor of the tip stays, and the marker says so",
         %{tmp_dir: dir, mirror: mirror} do
      other = git(~w(commit-tree -m other develop^{tree}), cd: work(dir))
      {_, 0} = push(dir, ["#{other}:refs/heads/other"])
      git(~w(update-ref refs/heads/green #{other}), cd: mirror)
      tip = commit(dir, "%{b: 1}\n")
      {_, 0} = push(dir, ["#{tip}:refs/heads/main"])

      assert {_, 1} = prove(dir, mirror)
      assert ref(mirror, "green") == other
      assert File.read!(marker(mirror)) =~ "#{tip}\tgreen #{other} is not an ancestor"
    end

    test "a green that is an ancestor of the tip moves to it", %{tmp_dir: dir, mirror: mirror} do
      commit(dir, "%{b: 1}\n")
      tip = commit(dir, "%{c: 1}\n")
      {_, 0} = push(dir, ["#{tip}:refs/heads/main"])

      assert {_, 0} = prove(dir, mirror)
      assert ref(mirror, "green") == tip
    end
  end

  describe "deployment/FR-295/S2" do
    @describetag scenario: "deployment/FR-295/S2"
    setup :ready

    test "the night proves the tip with prepush and then every tier, and leaves green",
         %{tmp_dir: dir, mirror: mirror, first: tip} do
      assert {_, 0} = prove(dir, mirror)

      assert [
               "mix gatehouse.heavy enqueue --branch main --sha " <> queued,
               "mix gatehouse.vm_flags at " <> flags,
               "mix deps.get at " <> deps,
               "mix deps.get at " <> deps,
               "mix prepush at " <> a,
               "mix help test.tiers at " <> help,
               "LAGRANGE_TOPOLOGY_CONTAINER=1 mix test.tiers at " <> b
             ] = mix_lines(dir)

      assert String.starts_with?(queued, tip <> " ")
      assert Enum.all?([flags, deps, a, help, b], &(&1 == tip))
      assert File.read!(full(mirror)) == "#{tip}\tpassed\n"
      assert ref(mirror, "green") == tip
      refute File.exists?(marker(mirror))
    end
  end

  describe "deployment/FR-295/S3" do
    @describetag scenario: "deployment/FR-295/S3"
    setup :ready

    test "the converge writes the service without a timer, and the service proves a tip once",
         %{tmp_dir: dir, mirror: mirror, first: tip} do
      timer = Path.join(units(dir), "lagrange-green-full.timer")
      wants = Path.join(units(dir), "timers.target.wants/lagrange-green-full.timer")
      refute File.exists?(timer)
      refute File.exists?(wants)

      [command] = exec_starts(dir, "lagrange-green-full.service")
      assert {_, 0} = System.cmd("sh", ["-c", command], stderr_to_stdout: true, env: env(dir))
      assert {_, 0} = System.cmd("sh", ["-c", command], stderr_to_stdout: true, env: env(dir))

      assert [_] = Enum.filter(mix_lines(dir), &(&1 =~ "mix prepush"))
      assert File.read!(full(mirror)) == "#{tip}\tpassed\n"

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    test "a set schedule writes and enables the timer, and an empty one removes it", %{
      tmp_dir: dir
    } do
      timer = Path.join(units(dir), "lagrange-green-full.timer")
      wants = Path.join(units(dir), "timers.target.wants/lagrange-green-full.timer")
      nightly = %{"lagrange_loop_green_full_schedule" => "*-*-* 03:00:00"}

      {out, 0} = converge(dir, @marked, nightly)
      assert File.read!(timer) =~ "OnCalendar=*-*-* 03:00:00", out
      assert File.read!(timer) =~ "Persistent=true", out
      assert File.read_link!(wants) == "../lagrange-green-full.timer"

      {out, 0} = converge(dir, @marked, nightly)
      assert out =~ "changed=0", out

      {out, 0} = converge(dir, @marked)
      refute File.exists?(timer), out
      refute File.exists?(wants), out
      assert File.exists?(Path.join(units(dir), "lagrange-green-full.service")), out
    end
  end

  describe "deployment/FR-295/S4" do
    @describetag scenario: "deployment/FR-295/S4"
    setup :ready

    test "a failed tier marks main red, leaves green, and holds no landing",
         %{tmp_dir: dir, mirror: mirror, first: tip} do
      File.write!(Path.join(dir, "mix_fails"), "test.tiers")
      log = "#{logs(dir)}/prepush-#{String.slice(tip, 0, 8)}.log"

      assert {_, 1} = prove(dir, mirror)
      assert File.read!(full(mirror)) == "#{tip}\tfailed #{log}\n"
      assert File.read!(marker(mirror)) == "#{tip}\t#{log}\n"
      assert ref(mirror, "green") == tip

      landed = commit(dir, "%{b: 1}\n")
      assert {_, 0} = push(dir, ["#{landed}:refs/heads/main", "#{landed}:refs/heads/green"])
      assert ref(mirror, "main") == landed
    end
  end

  describe "two repositories marked prepush" do
    @two [
      %{"name" => "demo", "branch" => "develop", "prepush" => true},
      %{"name" => "other", "branch" => "develop", "prepush" => true}
    ]

    test "the one nightly unit proves the main of each repository in its own clone, and a second converge settles",
         %{tmp_dir: dir} do
      demo = seed_mirror(dir)
      first = git(~w(rev-parse develop), cd: demo)
      {_, 0} = push(dir, ["develop:refs/heads/main", "develop:refs/heads/green"])
      other = Path.join(dir, "srv/git/other.git")
      git(~w(init --bare --initial-branch=develop #{other}))
      tip = commit(dir, "%{other: 1}\n")

      git(~w(push #{other} develop develop:refs/heads/main develop:refs/heads/green),
        cd: work(dir)
      )

      {out, code} = converge(dir, @two)
      assert code == 0, out
      {out, 0} = converge(dir, @two)
      assert out =~ "changed=0", out

      commands = exec_starts(dir, "lagrange-green-full.service")
      assert length(commands) == 2, Enum.join(commands, "\n")
      assert Enum.at(commands, 0) =~ "demo.git" and Enum.at(commands, 1) =~ "other.git"

      unit = File.read!(Path.join(units(dir), "lagrange-green-full.service"))
      assert length(Regex.scan(~r/^ExecStart=-/m, unit)) == 2, unit

      for command <- commands do
        assert {_, 0} = System.cmd("sh", ["-c", command], stderr_to_stdout: true, env: env(dir))
      end

      assert File.read!(full(demo)) == "#{first}\tpassed\n"
      assert File.read!(full(other)) == "#{tip}\tpassed\n"
      assert ref(other, "green") == tip
    end
  end

  describe "deployment/FR-443/S2" do
    @describetag scenario: "deployment/FR-443/S2"
    setup :ready

    test "deployment/FR-443/S2 the proof that moves green forwards the held main",
         %{tmp_dir: dir, mirror: mirror} do
      target = Path.join(dir, "github/demo.git")
      git(~w(init --bare --initial-branch=main #{target}))
      key = Path.join(dir, "keys/lagrange_forward")
      File.mkdir_p!(Path.dirname(key))
      File.write!(key, "not a key\n")
      row = Map.merge(hd(@marked), %{"forward" => target, "forward_key" => key})
      {out, 0} = converge(dir, [row])

      tip = commit(dir, "%{b: 1}\n")

      # The hook forwards in the foreground with LAGRANGE_FORWARD_WAIT, so the push returns after it.
      {_, 0} =
        System.cmd("git", ["push", mirror, "#{tip}:refs/heads/main"],
          cd: work(dir),
          stderr_to_stdout: true,
          env: [{"LAGRANGE_FORWARD_WAIT", "1"} | env(dir)]
        )

      log = File.read!(Path.join(mirror, "forward.log"))
      assert log =~ "main held at #{tip}", log
      assert ref(target, "main") != tip, out

      assert {_, 0} = prove(dir, mirror)
      assert ref(mirror, "green") == tip
      assert ref(target, "main") == tip, File.read!(Path.join(mirror, "forward.log"))
      assert ref(target, "green") == tip
    end
  end
end
