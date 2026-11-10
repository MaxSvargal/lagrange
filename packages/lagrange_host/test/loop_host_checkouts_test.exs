# protects: a loop account's clone is made from the mirror and reset only when every local commit is upstream by patch, a clean one behind the mirror fast-forwards and any other is kept and named, a foreign origin is kept and named, the host profile is written from the row and restored, a leftover ~/.profile.loop is noticed and untouched, and the setup runs once per lock file or profile and again after a failed one without failing the converge (deployment/FR-250/S2, S4, deployment/FR-253/S1 to S4, S8, deployment/FR-255/S1 to S3, deployment/FR-247/S1 idempotence, and each checkout has a server remote at its mirror, verification/FR-1158/S6); one owner holds a checkout of every repository row, each repository row's watch drives its unit, and each Claude account gets a 0700 directory, its plugins and a sign-in notice (deployment/FR-264/S1); a listed retired account's units stop once its running work ends and its data stays, a wait that runs out or a silent user manager fails the converge, and the owner listed as retired is refused; a live loop and an agent turn are waited for after a pause, and only the units found are stopped; a retired account a pool row names as user keeps its engine (deployment/FR-265/S1 to S5); a pool row naming another user writes no directory, a sudoers rule for lagrange-as alone, and the checkouts shared with the loop group (deployment/FR-264/S3)
defmodule LagrangeHost.LoopHostCheckoutsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag :tmp_dir

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  @bins %{
    "getent" => ~S|#!/bin/sh
case "$1" in
  group) echo "$2:x:$(id -g):$STUB_MEMBERS" ;;
  *) echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh" ;;
esac
|,
    "lagrange-as" => ~S|#!/bin/sh
export STUB_USER="$2"
shift 2
exec "$@"
|,
    "claude" => ~S|#!/bin/sh
echo "claude $*" >> "$STUB_LOG"
if [ -e "$STUB_CLAUDE_FAIL" ]; then echo "marketplace refused: offline" >&2; exit 1; fi
d="${CLAUDE_CONFIG_DIR:-$PWD/.claude}/plugins"
mkdir -p "$d"
case "$2 $3" in
  "marketplace add") printf '{"demo-market":{"source":{"source":"directory","path":"%s"}}}\n' "$4" > "$d/known_marketplaces.json" ;;
esac
case "$2" in
  install) printf '{"version":2,"plugins":{"%s":[{"installPath":"/x"}]}}\n' "$3" > "$d/installed_plugins.json" ;;
esac
|,
    "mix" => ~S|#!/bin/sh
echo "mix $* in $(pwd)" >> "$STUB_LOG"
if [ "$1 $2" = "lagrange.loop setup" ] && [ -e "$STUB_MIX_FAIL" ]; then echo "setup refused: boom" >&2; exit 1; fi
live="$STUB_HOMES/live.$STUB_USER"
if [ "$1 $2" = "lagrange.loop status" ]; then
  if [ -s "$live" ] && [ "$(cat "$live")" -gt 0 ]; then
    echo $(($(cat "$live") - 1)) > "$live"
    echo '{"loops":[{"id":"l1","changes":["c"],"outcome":null}],"runs":[]}'
  else
    [ -e "$live" ] && { rm -f "$live"; echo "ended: live loops" >> "$STUB_LOG"; }
    echo '{"loops":[],"runs":[]}'
  fi
fi
|,
    "ps" => ~S|#!/bin/sh
turn="$STUB_HOMES/turn.$STUB_USER"
if [ ! -s "$turn" ]; then exit 0; fi
n=$(head -n 1 "$turn")
if [ "$n" -le 0 ]; then rm -f "$turn"; echo "ended: turn" >> "$STUB_LOG"; exit 0; fi
{ echo $((n - 1)); tail -n +2 "$turn"; } > "$turn.next" && mv "$turn.next" "$turn"
tail -n +2 "$turn"
|,
    "visudo" => ~S|#!/bin/sh
echo "visudo $*" >> "$STUB_LOG"
|,
    "setfacl" => ~S'#!/bin/sh
echo "setfacl $*" >> "$STUB_LOG"
g=${2#g:}
echo "${g%%:*}" > "$STUB_HOMES/acl$(printf %s "$3" | tr / _)"
',
    "getfacl" => ~S'#!/bin/sh
f="$STUB_HOMES/acl$(printf %s "$2" | tr / _)"
[ -e "$f" ] && echo "group:$(cat "$f"):--x"
exit 0
',
    "systemctl" => ~S{#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
if [ -e "$STUB_BUS_DOWN.$STUB_USER" ]; then echo "Failed to connect to bus" >&2; exit 1; fi
cmd=$2
shift 2
if [ "$cmd" = show ]; then
  case "$2" in
    WorkingDirectory) echo "$STUB_HOMES/$STUB_USER/loops/demo" ;;
    Environment) echo "MIX_ENV=dev" ;;
  esac
  exit 0
fi
for unit; do
  case "$unit" in -*) continue ;; esac
  state="$STUB_HOMES/on.$STUB_USER.$unit"
  run="$STUB_HOMES/run.$STUB_USER.$unit"
  case "$cmd" in
    is-enabled) [ -e "$state" ] || exit 1 ;;
    is-active)
      if [ -s "$run" ]; then
        n=$(cat "$run")
        if [ "$n" -le 0 ]; then rm -f "$run"; echo "ended: $unit" >> "$STUB_LOG"; exit 1; fi
        echo $((n - 1)) > "$run"
        exit 0
      fi
      [ -e "$state" ] || [ -e "$run" ] || exit 1 ;;
    enable) if [ -e "$STUB_UNIT_FAIL" ]; then echo "Failed to connect to bus" >&2; exit 1; fi; touch "$state" ;;
    disable) rm -f "$state" ;;
    stop) rm -f "$run" ;;
  esac
done
}
  }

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

  # A mirror with one commit on `develop` and a `mix.lock`, as a person's push leaves it.
  defp seed_mirror(dir) do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.dirname(mirror))
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(init --initial-branch=develop #{work}))
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add mix.lock), cd: work)
    git(~w(commit -m first), cd: work)
    git(~w(push #{mirror} develop), cd: work)
    mirror
  end

  defp advance_mirror(dir, mirror, name) do
    work = Path.join(dir, "work")
    File.write!(Path.join(work, name), "new\n")
    git(~w(add #{name}), cd: work)
    git(~w(commit -m #{name}), cd: work)
    git(~w(push #{mirror} develop), cd: work)
  end

  defp seed_clone(dir, mirror) do
    File.mkdir_p!(Path.dirname(clone(dir, "dev1")))
    git(~w(clone --branch develop #{mirror} #{clone(dir, "dev1")}))
  end

  defp converge(dir, owner, opts \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "homes"))
    File.mkdir_p!(Path.join(dir, "sudoers.d"))
    File.touch!(Path.join(dir, "log"))
    unit_fail = Path.join(dir, "unit_fails")
    if opts[:unit_fails], do: File.touch!(unit_fail), else: File.rm(unit_fail)
    claude_fail = Path.join(dir, "claude_fails")
    if opts[:claude_fails], do: File.touch!(claude_fail), else: File.rm(claude_fail)
    fail = Path.join(dir, "mix_fails")
    if opts[:mix_fails], do: File.touch!(fail), else: File.rm(fail)

    include = fn file ->
      %{"ansible.builtin.include_role" => %{"name" => "loop_host", "tasks_from" => file}}
    end

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_loop_group" => group(),
            "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
            "lagrange_loop_mirror_owner" => user(),
            "lagrange_loop_mirror_root_group" => group(),
            "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
            "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
            "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
            "lagrange_loop_prepush_owner" => user(),
            "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
            "lagrange_loop_repos" => opts[:repos] || [%{"name" => "demo", "branch" => "develop"}],
            "lagrange_loop_owner" => owner,
            "lagrange_loop_claude_accounts" => opts[:claude] || [],
            "lagrange_loop_retired" => opts[:retired] || [],
            "lagrange_loop_retire_wait" => opts[:wait] || 30
          },
          tasks:
            Enum.map(
              opts[:tasks] ||
                ~w(accounts_exist.yml retire.yml mirrors.yml checkouts.yml),
              include
            )
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml) ++
        if(opts[:check], do: ["--check"], else: []),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"GIT_CONFIG_SYSTEM", Path.join(dir, "gitconfig")},
        {"GIT_CONFIG_GLOBAL", Path.join(dir, "gitconfig.global")},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_MIX_FAIL", fail},
        {"STUB_CLAUDE_FAIL", claude_fail},
        {"STUB_UNIT_FAIL", Path.join(dir, "unit_fails")},
        {"STUB_MEMBERS", Enum.join(opts[:members] || [], ",")},
        {"STUB_BUS_DOWN", Path.join(dir, "bus_down")},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp setups(dir) do
    dir
    |> Path.join("log")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.count(&(&1 =~ "lagrange.loop setup"))
  end

  defp home(dir, name), do: Path.join([dir, "homes", name])
  defp clone(dir, name), do: Path.join([home(dir, name), "loops", "demo"])
  defp profile(dir, name), do: Path.join([home(dir, name), ".config/lagrange/loop_host.exs"])

  @accounts %{"name" => "dev1", "lanes" => 3, "plan" => "max_5x"}

  describe "deployment/FR-250/S4" do
    @describetag scenario: "deployment/FR-250/S4"

    test "the profile is written from the row, a hand edit is restored, and the old file is only noticed",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      File.mkdir_p!(home(dir, "dev1"))
      old = Path.join(home(dir, "dev1"), ".profile.loop")
      File.write!(old, "export LAGRANGE_LOOP_DATABASE_URL=x\n")

      {out, 0} = converge(dir, @accounts)

      assert {terms, _} = Code.eval_file(profile(dir, "dev1"))

      assert terms[:database] ==
               "ecto://dev1@localhost/lagrange_loop_dev1?socket_dir=/var/run/postgresql"

      assert terms[:lanes] == 3
      assert terms[:service] == :systemd
      assert terms[:plan] == :max_5x
      {uid, 0} = System.cmd("id", ["-u"])
      assert terms[:docker_host] == "unix:///run/user/#{String.trim(uid)}/docker.sock"
      assert out =~ "superseded", out
      assert File.read!(old) == "export LAGRANGE_LOOP_DATABASE_URL=x\n"
      assert setups(dir) == 1

      File.write!(profile(dir, "dev1"), "[database: \"ecto://x@localhost/other\"]\n")
      {out, 0} = converge(dir, @accounts)

      assert {terms, _} = Code.eval_file(profile(dir, "dev1"))
      assert terms[:database] =~ "lagrange_loop_dev1", out
      assert setups(dir) == 2, out
    end
  end

  describe "deployment/FR-250/S2" do
    @describetag scenario: "deployment/FR-250/S2"

    test "an existing checkout keeps its commit and its uncommitted file", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      File.mkdir_p!(Path.dirname(clone(dir, "dev1")))
      git(~w(clone --branch develop #{mirror} #{clone(dir, "dev1")}))
      git(~w(commit --allow-empty -m mine), cd: clone(dir, "dev1"))
      File.write!(Path.join(clone(dir, "dev1"), "scratch.txt"), "mine\n")
      head = git(~w(rev-parse HEAD), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: clone(dir, "dev1")) == head, out
      assert File.read!(Path.join(clone(dir, "dev1"), "scratch.txt")) == "mine\n"
    end

    test "a foreign origin is kept and both URLs are named", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      File.mkdir_p!(Path.dirname(clone(dir, "dev1")))
      git(~w(clone --branch develop #{mirror} #{clone(dir, "dev1")}))
      git(~w(remote set-url origin https://example.invalid/demo.git), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts)

      assert git(~w(remote get-url origin), cd: clone(dir, "dev1")) ==
               "https://example.invalid/demo.git"

      assert out =~ "https://example.invalid/demo.git", out
      assert out =~ mirror, out
    end
  end

  describe "verification/FR-1158/S6" do
    @describetag scenario: "verification/FR-1158/S6"

    test "a checkout gets a server remote at its mirror, a wrong one is re-pointed, and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)

      {out, 0} = converge(dir, @accounts)
      assert git(~w(remote get-url server), cd: clone(dir, "dev1")) == mirror, out

      git(~w(remote set-url server /elsewhere.git), cd: clone(dir, "dev1"))
      {out, 0} = converge(dir, @accounts)
      assert git(~w(remote get-url server), cd: clone(dir, "dev1")) == mirror, out

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
      assert git(~w(remote get-url origin), cd: clone(dir, "dev1")) == mirror
    end
  end

  describe "deployment/FR-253/S1" do
    @describetag scenario: "deployment/FR-253/S1"

    test "a clean checkout behind the mirror fast-forwards and its setup runs again",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      want = git(~w(rev-parse develop), cd: mirror)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: clone(dir, "dev1")) == want, out
      assert File.exists?(Path.join(clone(dir, "dev1"), "second.txt"))
      refute out =~ "warning:", out
      assert setups(dir) == 1
    end

    test "a checkout already at the mirror is left and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)

      {_, 0} = converge(dir, @accounts)
      {out, 0} = converge(dir, @accounts)

      assert out =~ "changed=0", out
      refute out =~ "warning:", out
    end
  end

  describe "deployment/FR-253/S2" do
    @describetag scenario: "deployment/FR-253/S2"

    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      %{mirror: mirror, path: clone(dir, "dev1")}
    end

    defp assert_kept(dir, path, head, reason) do
      {out, 0} = converge(dir, @accounts)
      assert git(~w(rev-parse HEAD), cd: path) == head, out
      assert out =~ ~r/warning: dev1's checkout \S+ stays where it is;[^"]*#{reason}/s, out
      out
    end

    test "a dirty worktree is kept and named", %{tmp_dir: dir, path: path} do
      File.write!(Path.join(path, "scratch.txt"), "mine\n")
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "dirty")
      assert File.read!(Path.join(path, "scratch.txt")) == "mine\n"
    end

    test "another branch with a local commit is kept and named", %{tmp_dir: dir, path: path} do
      git(~w(checkout -b topic), cd: path)
      git(~w(commit --allow-empty -m mine), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "branch topic")
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "topic"
    end

    test "another branch with a modified tracked file is kept and named",
         %{tmp_dir: dir, path: path} do
      git(~w(checkout -b topic), cd: path)
      File.write!(Path.join(path, "mix.lock"), "%{mine: 1}\n")
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "branch topic")
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "topic"
      assert File.read!(Path.join(path, "mix.lock")) == "%{mine: 1}\n"
    end

    test "another branch beside a local row branch the mirror does not contain is kept and named",
         %{tmp_dir: dir, path: path} do
      git(~w(commit --allow-empty -m mine), cd: path)
      git(~w(checkout -b topic develop~1), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "branch topic")
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "topic"
    end

    test "a detached HEAD is kept and named", %{tmp_dir: dir, path: path} do
      git(~w(checkout --detach), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "detached")
    end

    test "a diverged branch is kept and named", %{tmp_dir: dir, path: path} do
      git(~w(commit --allow-empty -m mine), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "diverged")
    end

    test "a branch ahead of the mirror is kept and named", %{
      tmp_dir: dir,
      mirror: mirror,
      path: path
    } do
      git(~w(pull --ff-only), cd: path)
      git(~w(commit --allow-empty -m mine), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)
      assert git(~w(rev-parse develop), cd: mirror) != head
      assert_kept(dir, path, head, "ahead")
    end
  end

  describe "deployment/FR-253/S6" do
    @describetag scenario: "deployment/FR-253/S6"

    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      git(~w(checkout -b topic), cd: clone(dir, "dev1"))
      %{path: clone(dir, "dev1"), want: git(~w(rev-parse develop), cd: mirror)}
    end

    test "a clean checkout on another branch switches to the branch of its row and fast-forwards",
         %{tmp_dir: dir, path: path, want: want} do
      File.write!(Path.join(path, "scratch.txt"), "mine\n")

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "develop", out
      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert File.read!(Path.join(path, "scratch.txt")) == "mine\n"
      refute out =~ "warning:", out

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
    end

    test "a missing local branch is created tracking the mirror",
         %{tmp_dir: dir, path: path, want: want} do
      git(~w(branch -D develop), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "develop", out
      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert git(~w(rev-parse --abbrev-ref develop@{upstream}), cd: path) == "origin/develop"
      refute out =~ "warning:", out
    end
  end

  describe "deployment/FR-253/S7" do
    @describetag scenario: "deployment/FR-253/S7"

    test "a check run leaves a clean checkout on another branch where it is", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      path = clone(dir, "dev1")
      git(~w(checkout -b topic), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)

      {out, 0} = converge(dir, @accounts, check: true)

      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "topic", out
      assert git(~w(rev-parse HEAD), cd: path) == head, out
    end
  end

  describe "deployment/FR-253/S8" do
    @describetag scenario: "deployment/FR-253/S8"

    test "a diverged checkout whose every local commit the mirror holds by patch moves onto the branch of the mirror",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      path = clone(dir, "dev1")
      File.write!(Path.join(path, "local.txt"), "new\n")
      git(~w(add local.txt), cd: path)
      git(~w(commit -m priority), cd: path)
      advance_mirror(dir, mirror, "local.txt")
      advance_mirror(dir, mirror, "second.txt")
      want = git(~w(rev-parse develop), cd: mirror)
      assert git(~w(rev-parse HEAD), cd: path) != git(~w(rev-parse develop~1), cd: mirror)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "develop", out
      assert File.exists?(Path.join(path, "second.txt"))
      refute out =~ "warning:", out
      assert setups(dir) == 1

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
    end

    test "a diverged checkout with one local commit the mirror lacks is kept and named",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      path = clone(dir, "dev1")
      File.write!(Path.join(path, "local.txt"), "new\n")
      git(~w(add local.txt), cd: path)
      git(~w(commit -m priority), cd: path)
      File.write!(Path.join(path, "other.txt"), "mine\n")
      git(~w(add other.txt), cd: path)
      git(~w(commit -m other), cd: path)
      advance_mirror(dir, mirror, "local.txt")
      advance_mirror(dir, mirror, "second.txt")
      head = git(~w(rev-parse HEAD), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == head, out
      assert out =~ ~r/warning: dev1's checkout \S+ stays where it is;[^"]*diverged/s, out
    end
  end

  describe "deployment/FR-253/S3" do
    @describetag scenario: "deployment/FR-253/S3"

    test "a check run leaves a checkout behind the mirror where it is", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      head = git(~w(rev-parse HEAD), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts, check: true)

      assert git(~w(rev-parse HEAD), cd: clone(dir, "dev1")) == head, out
      assert git(~w(rev-parse refs/remotes/origin/develop), cd: clone(dir, "dev1")) == head
    end
  end

  describe "deployment/FR-253/S4" do
    @describetag scenario: "deployment/FR-253/S4"

    test "a setup that fails is named, writes no stamp and is run again by the next converge",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      stamp = Path.join(home(dir, "dev1"), ".local/state/lagrange/loop_setup.demo")

      {out, 0} = converge(dir, @accounts, mix_fails: true)

      assert out =~ ~r/warning: the setup of dev1's demo failed[^"]*setup refused: boom/s, out
      assert setups(dir) == 1
      refute File.exists?(stamp)

      {out, 0} = converge(dir, @accounts)
      assert setups(dir) == 2, out
      assert File.exists?(stamp)
      refute out =~ "warning:", out
    end
  end

  describe "LagrangeHost.LocalPlay.cmd/2/watch-unit" do
    @describetag subject: "LagrangeHost.LocalPlay.cmd/2/watch-unit"

    @unit "lagrange-loop-demo.service"
    @owner %{"name" => "dev1"}
    @watching [repos: [%{"name" => "demo", "branch" => "develop", "watch" => true}]]

    defp unit_file(dir) do
      path = Path.join(home(dir, "dev1"), ".config/systemd/user/#{@unit}")
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "[Service]\n")
    end

    defp systemctl(dir, verb) do
      dir
      |> Path.join("log")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.count(&(&1 =~ ~r/^systemctl --user #{verb}\b/))
    end

    setup %{tmp_dir: dir} do
      seed_mirror(dir)
      unit_file(dir)
      :ok
    end

    test "watch enables and starts the unit once and a second converge leaves it", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @owner, @watching)

      assert systemctl(dir, "enable --now #{@unit}") == 1, out
      refute out =~ "warning:", out

      {out, 0} = converge(dir, @owner, @watching)

      assert systemctl(dir, "enable --now") == 1, out
    end

    test "no watch stops and disables a unit that runs, and leaves a stopped one", %{tmp_dir: dir} do
      {_, 0} = converge(dir, @owner, @watching)
      {out, 0} = converge(dir, @owner)

      assert systemctl(dir, "disable --now #{@unit}") == 1, out

      {out, 0} = converge(dir, @owner)

      assert systemctl(dir, "disable --now") == 1, out
    end

    test "no unit written means nothing to enable", %{tmp_dir: dir} do
      File.rm!(Path.join(home(dir, "dev1"), ".config/systemd/user/#{@unit}"))

      {out, 0} = converge(dir, @owner, @watching)

      assert systemctl(dir, "enable") == 0, out
    end

    test "a failed enable is named and does not fail the converge", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @owner, [unit_fails: true] ++ @watching)

      assert out =~ ~r/warning: the loop unit #{@unit} of dev1[^"]*Failed to connect to bus/s, out
    end

    test "a failed setup leaves the unit alone", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @owner, [mix_fails: true] ++ @watching)

      assert systemctl(dir, "enable") == 0, out
    end

    test "a check run changes no unit", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @owner, [check: true] ++ @watching)

      assert systemctl(dir, "enable") == 0, out
      assert systemctl(dir, "disable") == 0, out
    end
  end

  defp publish_marketplace(dir, mirror) do
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.join(work, ".claude-plugin"))
    File.mkdir_p!(Path.join(work, ".claude"))

    File.write!(
      Path.join(work, ".claude-plugin/marketplace.json"),
      ~s({"name": "demo-market", "plugins": [{"name": "demo-plugin", "source": "./p"}]})
    )

    File.write!(
      Path.join(work, ".claude/settings.json"),
      ~s({"enabledPlugins": {"demo-plugin@demo-market": true, "other@elsewhere": true}})
    )

    git(~w(add .), cd: work)
    git(~w(commit -m market), cd: work)
    git(~w(push #{mirror} develop), cd: work)
  end

  defp claude_calls(dir) do
    dir
    |> Path.join("log")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.filter(&(&1 =~ ~r/^claude /))
  end

  @plugin_task ~r/TASK \[loop_host : The checkout's own marketplace[^\n]*\n(\w+):/

  describe "deployment/FR-255/S1" do
    @describetag scenario: "deployment/FR-255/S1"

    test "the checkout becomes the marketplace and its enabled plugin is installed once",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)

      {out, 0} = converge(dir, @accounts)

      assert Regex.run(@plugin_task, out) |> Enum.at(1) == "changed", out

      assert claude_calls(dir) == [
               "claude plugin marketplace add #{clone(dir, "dev1")}",
               "claude plugin install demo-plugin@demo-market"
             ]

      {out, 0} = converge(dir, @accounts)

      assert Regex.run(@plugin_task, out) |> Enum.at(1) == "ok", out
      assert length(claude_calls(dir)) == 2
    end

    test "a checkout with no marketplace runs no plugin command", %{tmp_dir: dir} do
      seed_mirror(dir)

      {out, 0} = converge(dir, @accounts)

      assert claude_calls(dir) == [], out
    end

    test "a check run changes no marketplace", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)
      seed_clone(dir, mirror)

      {out, 0} = converge(dir, @accounts, check: true)

      assert claude_calls(dir) == [], out
    end
  end

  describe "deployment/FR-255/S2" do
    @describetag scenario: "deployment/FR-255/S2"

    test "a marketplace known at another path is re-pointed and its plugin updated",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)
      plugins = Path.join(home(dir, "dev1"), ".claude/plugins")
      File.mkdir_p!(plugins)

      File.write!(
        Path.join(plugins, "known_marketplaces.json"),
        ~s({"demo-market": {"source": {"source": "directory", "path": "/old/place"}}})
      )

      File.write!(
        Path.join(plugins, "installed_plugins.json"),
        ~s({"plugins": {"demo-plugin@demo-market": [{"installPath": "/x"}]}})
      )

      {out, 0} = converge(dir, @accounts)

      assert claude_calls(dir) == [
               "claude plugin marketplace add #{clone(dir, "dev1")}",
               "claude plugin update demo-plugin@demo-market"
             ],
             out
    end
  end

  describe "deployment/FR-255/S2 advance" do
    @describetag scenario: "deployment/FR-255/S2"

    test "an installed plugin recorded at an older commit is updated once the checkout advances",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)
      {_, 0} = converge(dir, @accounts)
      installed = Path.join(home(dir, "dev1"), ".claude/plugins/installed_plugins.json")

      File.write!(
        installed,
        ~s({"plugins": {"demo-plugin@demo-market": [{"installPath": "/x", "gitCommitSha": "old"}]}})
      )

      {_, 0} = converge(dir, @accounts)

      assert List.last(claude_calls(dir)) == "claude plugin update demo-plugin@demo-market"
      assert length(claude_calls(dir)) == 3
    end
  end

  describe "deployment/FR-255/S3" do
    @describetag scenario: "deployment/FR-255/S3"

    test "a marketplace that cannot be added is named and does not fail the converge",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)

      {out, 0} = converge(dir, @accounts, claude_fails: true)

      assert out =~ ~r/warning: the marketplace demo-market[^"]*marketplace refused: offline/s,
             out

      assert out =~ "the plugins of dev1's demo are not set up", out
      assert setups(dir) == 1
    end
  end

  describe "deployment/FR-247/S1" do
    @describetag scenario: "deployment/FR-247/S1"

    test "a missing checkout is cloned, set up once, and a second converge changes nothing",
         %{tmp_dir: dir} do
      seed_mirror(dir)

      {out, 0} = converge(dir, @accounts)
      assert File.exists?(Path.join(clone(dir, "dev1"), "mix.lock")), out
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: clone(dir, "dev1")) == "develop"
      assert setups(dir) == 1

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
      assert setups(dir) == 1
    end
  end

  defp mirror_copy(dir, name) do
    mirror = Path.join(dir, "srv/git/#{name}.git")
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(push #{mirror} develop), cd: Path.join(dir, "work"))
    mirror
  end

  defp unit_on?(dir, user, unit),
    do: File.exists?(Path.join([dir, "homes", "on.#{user}.#{unit}"]))

  describe "deployment/FR-264/S1" do
    @describetag scenario: "deployment/FR-264/S1"

    test "one owner holds a checkout of every product and a directory per Claude account",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      mirror_copy(dir, "fresh")
      publish_marketplace(dir, mirror)

      for name <- ~w(demo fresh) do
        path = Path.join(home(dir, "dev1"), ".config/systemd/user/lagrange-loop-#{name}.service")
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, "[Service]\n")
      end

      signed = Path.join(home(dir, "dev1"), ".claude")
      File.mkdir_p!(signed)
      File.touch!(Path.join(signed, ".credentials.json"))
      fresh = Path.join(home(dir, "dev1"), ".config/lagrange/claude/dev2")
      made = Path.join(home(dir, "dev1"), ".config/lagrange/claude/dev1")

      opts = [
        repos: [
          %{"name" => "demo", "branch" => "develop", "watch" => true},
          %{"name" => "fresh", "branch" => "develop"}
        ],
        claude: [%{"name" => "dev1"}, %{"name" => "dev2"}]
      ]

      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)

      for name <- ~w(demo fresh) do
        assert File.exists?(Path.join([home(dir, "dev1"), "loops", name, "mix.lock"])), out
      end

      assert unit_on?(dir, "dev1", "lagrange-loop-demo.service"), out
      refute unit_on?(dir, "dev1", "lagrange-loop-fresh.service"), out
      assert %File.Stat{type: :directory, mode: mode} = File.stat!(fresh)
      assert Bitwise.band(mode, 0o777) == 0o700

      assert {terms, _} = Code.eval_file(profile(dir, "dev1"))
      assert terms[:accounts] == [[name: "dev1"], [name: "dev2", dir: fresh]]
      refute File.exists?(made), out

      assert out =~ "CLAUDE_CONFIG_DIR=#{fresh} claude /login", out
      refute out =~ "account dev1 holds no sign-in", out

      for config <- [signed, fresh] do
        assert File.exists?(Path.join(config, "plugins/installed_plugins.json")), out
      end

      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)
      assert out =~ "changed=0", out
    end
  end

  describe "deployment/FR-264/S3" do
    @describetag scenario: "deployment/FR-264/S3"

    defp tree(root) do
      root
      |> Path.join("**")
      |> Path.wildcard(match_dot: true)
      |> Enum.reject(&(File.lstat!(&1).type == :symlink))
    end

    defp snapshot(root),
      do:
        Map.new(
          tree(root),
          &{&1, File.stat!(&1, time: :posix) |> Map.take([:mtime, :mode, :size])}
        )

    test "the default sign-in of another user joins the pool and the checkouts of the owner are shared with the group",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)

      theirs = Path.join(home(dir, "dev2"), ".claude")
      File.mkdir_p!(theirs)
      File.write!(Path.join(theirs, "settings.json"), "{}\n")
      before = snapshot(home(dir, "dev2"))
      bin = Path.join(dir, "bin")
      sudoers = Path.join(dir, "sudoers.d/lagrange-loop-pool")
      opts = [claude: [%{"name" => "dev1"}, %{"user" => "dev2"}]]

      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)

      assert {terms, _} = Code.eval_file(profile(dir, "dev1"))
      assert terms[:accounts] == [[name: "dev1"], [name: "dev2", user: "dev2"]], out
      refute File.exists?(Path.join(home(dir, "dev1"), ".config/lagrange/claude/dev2")), out
      assert snapshot(home(dir, "dev2")) == before

      assert out =~
               "the Claude account dev2 holds no sign-in; sign it in once, as dev2: claude /login",
             out

      refute out =~ "CLAUDE_CONFIG_DIR=", out

      assert File.read!(sudoers) =~
               ~r/^dev1 ALL=\(root\) NOPASSWD: #{Regex.escape(bin)}\/lagrange-as dev2 \*$/m

      assert length(Regex.scan(~r/NOPASSWD/, File.read!(sudoers))) == 1
      assert Bitwise.band(File.stat!(sudoers).mode, 0o777) == 0o440

      {gid, 0} = System.cmd("id", ["-g"])
      gid = String.to_integer(String.trim(gid))
      loops = Path.dirname(clone(dir, "dev1"))

      for path <- tree(loops) do
        stat = File.stat!(path)
        assert stat.gid == gid, path
        assert Bitwise.band(stat.mode, 0o060) == 0o060, path
        if stat.type == :directory, do: assert(Bitwise.band(stat.mode, 0o2000) != 0, path)
      end

      assert git(~w(-C #{clone(dir, "dev1")} config core.sharedRepository)) == "group"

      assert File.read!(Path.join(dir, "log")) =~
               "setfacl -m g:#{group()}:x #{home(dir, "dev1")}\n"

      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)
      assert out =~ "changed=0", out
      assert snapshot(home(dir, "dev2")) == before
    end

    test "with no user row the sudoers file of the pool is removed", %{tmp_dir: dir} do
      seed_mirror(dir)
      sudoers = Path.join(dir, "sudoers.d/lagrange-loop-pool")
      File.mkdir_p!(Path.dirname(sudoers))
      File.write!(sudoers, "dev1 ALL=(root) NOPASSWD: /usr/local/bin/lagrange-as dev2 *\n")

      {out, 0} = converge(dir, %{"name" => "dev1"}, claude: [%{"name" => "dev1"}])
      refute File.exists?(sudoers), out
      refute File.read!(Path.join(dir, "log")) =~ "setfacl", out
    end
  end

  defp log_index(dir, pattern) do
    dir
    |> Path.join("log")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.find_index(&(&1 =~ pattern))
  end

  defp running(dir, calls) do
    File.mkdir_p!(Path.join(dir, "homes"))

    for unit <- ~w(lagrange-green.path docker.service),
        do: File.touch!(Path.join([dir, "homes", "on.dev2.#{unit}"]))

    File.write!(Path.join([dir, "homes", "run.dev2.docker.service"]), "")
    File.write!(Path.join([dir, "homes", "run.dev2.lagrange-green.service"]), "#{calls}")
  end

  describe "deployment/FR-265/S1" do
    @describetag scenario: "deployment/FR-265/S1"

    @former ~w(lagrange-loop-demo.service lagrange-green.path docker.service)

    test "the units of a listed account stop, its clone keeps an unpushed commit and a member not listed is untouched",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      old = Path.join([home(dir, "dev2"), "loops", "demo"])
      File.mkdir_p!(Path.dirname(old))
      git(~w(clone --branch develop #{mirror} #{old}))
      git(~w(commit --allow-empty -m unpushed), cd: old)
      head = git(~w(rev-parse HEAD), cd: old)

      for user <- ~w(dev2 dev3) do
        units = Path.join(home(dir, user), ".config/systemd/user")
        File.mkdir_p!(units)
        File.write!(Path.join(units, "lagrange-loop-demo.service"), "[Service]\n")
        for unit <- @former, do: File.touch!(Path.join([dir, "homes", "on.#{user}.#{unit}"]))
      end

      retire = [members: ~w(dev1 dev2 dev3), retired: ["dev2"]]
      {out, 0} = converge(dir, %{"name" => "dev1"}, retire)

      for unit <- @former do
        refute unit_on?(dir, "dev2", unit), out
        assert unit_on?(dir, "dev3", unit), out
      end

      assert git(~w(rev-parse HEAD), cd: old) == head
      assert out =~ "#{home(dir, "dev2")}/loops and #{home(dir, "dev2")}/prepush", out
      refute out =~ "dev3 is no longer", out

      {out, 0} = converge(dir, %{"name" => "dev1"}, retire)
      assert out =~ "changed=0", out
    end

    test "a listed account whose user manager does not answer fails the converge before the owner checkouts",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      File.touch!(Path.join(dir, "bus_down.dev2"))

      {out, 2} = converge(dir, %{"name" => "dev1"}, retired: ["dev2"])

      assert out =~
               ~r/the retired loop account dev2 could not be retired: its user manager does not answer/,
             out

      refute File.exists?(Path.join([home(dir, "dev1"), "loops", "demo"]))
    end
  end

  describe "deployment/FR-265/S5" do
    @describetag scenario: "deployment/FR-265/S5"

    test "a retired account that stays a pool account keeps its engine and its sign-in",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      units = Path.join(home(dir, "dev2"), ".config/systemd/user")
      File.mkdir_p!(units)
      File.mkdir_p!(Path.join(home(dir, "dev2"), "loops/demo"))
      File.write!(Path.join(units, "lagrange-loop-demo.service"), "[Service]\n")
      theirs = Path.join(home(dir, "dev2"), ".claude")
      File.mkdir_p!(theirs)
      File.write!(Path.join(theirs, "settings.json"), "{}\n")
      before = File.ls!(theirs) |> Enum.map(&File.stat!(Path.join(theirs, &1), time: :posix))

      for unit <- ~w(lagrange-loop-demo.service lagrange-green.path docker.service),
          do: File.touch!(Path.join([dir, "homes", "on.dev2.#{unit}"]))

      File.write!(Path.join([dir, "homes", "run.dev2.docker.service"]), "")

      opts = [
        members: ~w(dev1 dev2),
        retired: ["dev2"],
        claude: [%{"name" => "dev1"}, %{"user" => "dev2"}]
      ]

      {out, status} = converge(dir, %{"name" => "dev1"}, opts)
      assert status == 0, out

      refute unit_on?(dir, "dev2", "lagrange-loop-demo.service"), out
      refute unit_on?(dir, "dev2", "lagrange-green.path"), out
      assert unit_on?(dir, "dev2", "docker.service"), out
      assert File.exists?(Path.join([dir, "homes", "run.dev2.docker.service"])), out

      refute File.read!(Path.join(dir, "log")) =~
               ~r/systemctl --user (disable|stop) .*docker\.service/

      assert File.ls!(theirs) |> Enum.map(&File.stat!(Path.join(theirs, &1), time: :posix)) ==
               before

      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)
      assert out =~ "changed=0", out
    end
  end

  describe "deployment/FR-265/S2" do
    @describetag scenario: "deployment/FR-265/S2"

    test "a running proof is waited for: the path stops first, the engine after it, the owner checkouts last",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      running(dir, 3)

      {out, 0} = converge(dir, %{"name" => "dev1"}, retired: ["dev2"])

      path = log_index(dir, ~r/systemctl --user stop lagrange-green.path/)
      ended = log_index(dir, ~r/^ended: lagrange-green.service/)
      engine = log_index(dir, ~r/systemctl --user stop .*docker.service/)
      setup = log_index(dir, ~r/lagrange.loop setup/)
      assert path && ended && engine && setup, out
      assert path < ended and ended < engine and engine < setup, out
      refute File.exists?(Path.join([dir, "homes", "run.dev2.docker.service"])), out
    end

    test "a proof that outlasts the wait fails the converge naming the account and the proof",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      running(dir, 1000)

      {out, 2} = converge(dir, %{"name" => "dev1"}, retired: ["dev2"], wait: 2)

      assert out =~
               ~r/the retired loop account dev2 could not be retired: still running after 2s: lagrange-green.service/,
             out

      assert File.exists?(Path.join([dir, "homes", "run.dev2.docker.service"])), out
      refute log_index(dir, ~r/lagrange.loop setup/), out
      refute File.exists?(Path.join([home(dir, "dev1"), "loops", "demo"])), out
    end
  end

  describe "deployment/FR-265/S4" do
    @describetag scenario: "deployment/FR-265/S4"

    @loop "lagrange-loop-demo.service"

    defp cgroup(uid),
      do: "0::/user.slice/user-#{uid}.slice/user@#{uid}.service/app.slice/#{@loop}"

    defp uid, do: "id" |> System.cmd(["-u"]) |> elem(0) |> String.trim()

    defp live_loop(dir, polls, turn_polls, owner \\ uid()) do
      units = Path.join(home(dir, "dev2"), ".config/systemd/user")
      File.mkdir_p!(units)
      File.mkdir_p!(Path.join(home(dir, "dev2"), "loops/demo"))
      File.write!(Path.join(units, @loop), "[Service]\n")
      File.touch!(Path.join([dir, "homes", "on.dev2.#{@loop}"]))
      File.write!(Path.join([dir, "homes", "live.dev2"]), "#{polls}")

      File.write!(
        Path.join([dir, "homes", "turn.dev2"]),
        "#{turn_polls}\n#{cgroup(owner)} node /usr/lib/node_modules/@anthropic-ai/claude-code/cli.js -p\n"
      )
    end

    test "a live loop and a turn run by node are waited for after the pause, and no engine is stopped",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      live_loop(dir, 2, 4)

      {out, 0} = converge(dir, %{"name" => "dev1"}, retired: ["dev2"])

      pause = log_index(dir, ~r/^mix lagrange.loop pause .* in .*homes\/dev2\/loops\/demo$/)
      loops = log_index(dir, ~r/^ended: live loops/)
      turn = log_index(dir, ~r/^ended: turn/)
      stop = log_index(dir, ~r/systemctl --user stop .*#{@loop}/)
      assert pause && loops && turn && stop, out
      assert pause < loops and loops < stop and turn < stop, out
      refute log_index(dir, ~r/systemctl --user stop .*docker.service/), out
      refute unit_on?(dir, "dev2", @loop), out
      assert out =~ "paused", out
      assert out =~ "mix lagrange.loop release --force CHANGE", out
    end

    test "a turn run for another account under the same unit name is not waited for",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      live_loop(dir, 0, 1000, "99999")

      {out, 0} = converge(dir, %{"name" => "dev1"}, retired: ["dev2"], wait: 5)

      assert log_index(dir, ~r/systemctl --user stop .*#{@loop}/), out
      refute out =~ "an agent turn in", out
    end

    test "a live loop that outlasts the wait fails the converge naming it, with the unit still on",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      live_loop(dir, 1000, 0)

      {out, 2} = converge(dir, %{"name" => "dev1"}, retired: ["dev2"], wait: 2)

      assert out =~ ~r/could not be retired: still running after 2s: a live loop in /, out
      refute log_index(dir, ~r/systemctl --user stop .*#{@loop}/), out
    end
  end

  describe "deployment/FR-265/S3" do
    @describetag scenario: "deployment/FR-265/S3"

    test "the owner listed as retired fails the converge before any task changes the host",
         %{tmp_dir: dir} do
      seed_mirror(dir)

      {out, 2} = converge(dir, %{"name" => "dev1"}, retired: ["dev1"], tasks: ["main.yml"])

      assert out =~ ~r/lagrange_loop_retired names the loop owner dev1/, out
      assert File.read!(Path.join(dir, "log")) == "", out
      refute File.exists?(home(dir, "dev1")), out
    end
  end
end
