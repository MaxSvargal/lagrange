# protects: a loop account's clone is made from the mirror and never reset, a clean one behind the mirror fast-forwards and any other is kept and named, a foreign origin is kept and named, the host profile is written from the row and restored, a leftover ~/.profile.loop is noticed and untouched, and the setup runs once per lock file or profile and again after a failed one without failing the converge (deployment/FR-250/S2, S4, deployment/FR-253/S1 to S4, deployment/FR-247/S1 idempotence)
defmodule LagrangeHost.LoopHostCheckoutsTest do
  use ExUnit.Case, async: false

  @moduletag :tmp_dir

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  @bins %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
shift 2
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
echo "mix $* in $(pwd)" >> "$STUB_LOG"
if [ "$1 $2" = "lagrange.loop setup" ] && [ -e "$STUB_MIX_FAIL" ]; then echo "setup refused: boom" >&2; exit 1; fi
|,
    "systemctl" => ~S{#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
state="$STUB_HOMES/unit_on"
case "$2" in
  is-enabled | is-active) [ -e "$state" ] ;;
  enable) if [ -e "$STUB_UNIT_FAIL" ]; then echo "Failed to connect to bus" >&2; exit 1; fi; touch "$state" ;;
  disable) rm -f "$state" ;;
esac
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

  defp converge(dir, accounts, opts \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "homes"))
    File.touch!(Path.join(dir, "log"))
    unit_fail = Path.join(dir, "unit_fails")
    if opts[:unit_fails], do: File.touch!(unit_fail), else: File.rm(unit_fail)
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
            "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop"}],
            "lagrange_loop_accounts" => accounts
          },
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
        {"STUB_UNIT_FAIL", Path.join(dir, "unit_fails")},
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

  @accounts [%{"name" => "dev1", "repos" => ["demo"], "lanes" => 3, "plan" => "max_5x"}]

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

    test "another branch is kept and named", %{tmp_dir: dir, path: path} do
      git(~w(checkout -b topic), cd: path)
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
    @watching [%{"name" => "dev1", "repos" => ["demo"], "watch" => true}]
    @idle [%{"name" => "dev1", "repos" => ["demo"]}]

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
      {out, 0} = converge(dir, @watching)

      assert systemctl(dir, "enable --now #{@unit}") == 1, out
      refute out =~ "warning:", out

      {out, 0} = converge(dir, @watching)

      assert systemctl(dir, "enable --now") == 1, out
    end

    test "no watch stops and disables a unit that runs, and leaves a stopped one", %{tmp_dir: dir} do
      {_, 0} = converge(dir, @watching)
      {out, 0} = converge(dir, @idle)

      assert systemctl(dir, "disable --now #{@unit}") == 1, out

      {out, 0} = converge(dir, @idle)

      assert systemctl(dir, "disable --now") == 1, out
    end

    test "no unit written means nothing to enable", %{tmp_dir: dir} do
      File.rm!(Path.join(home(dir, "dev1"), ".config/systemd/user/#{@unit}"))

      {out, 0} = converge(dir, @watching)

      assert systemctl(dir, "enable") == 0, out
    end

    test "a failed enable is named and does not fail the converge", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @watching, unit_fails: true)

      assert out =~ ~r/warning: the loop unit #{@unit} of dev1[^"]*Failed to connect to bus/s, out
    end

    test "a failed setup leaves the unit alone", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @watching, mix_fails: true)

      assert systemctl(dir, "enable") == 0, out
    end

    test "a check run changes no unit", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @watching, check: true)

      assert systemctl(dir, "enable") == 0, out
      assert systemctl(dir, "disable") == 0, out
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
end
