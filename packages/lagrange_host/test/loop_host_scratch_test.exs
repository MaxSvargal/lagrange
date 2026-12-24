# protects: deployment/FR-357 the loop_host role keeps a host's scratch space under a ceiling: tmpfiles rules aged 1 day for every account's temporary paths, one daily sweep per loop account run through lagrange-as, the checkout files owned by the account, a journald cap, and a second converge that changes nothing; the sweep removes an account's old directories, reports the path it cannot remove with its owner, and keeps a new one
defmodule LagrangeHost.LoopHostScratchTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 5, user: 0, group: 0]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @verify Path.join(LagrangeHost.priv(), "ansible/molecule/loop_host/verify.yml")
  @accounts ["dev1", "dev2"]

  @bins %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
echo "lagrange-as $*" >> "$STUB_LOG"
while [ "${1#-}" != "$1" ]; do shift; done
acct="$1"
shift
export HOME="$STUB_HOMES/$acct"
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
echo "mix $* in $(pwd)" >> "$STUB_LOG"
|,
    "docker" => ~S|#!/bin/sh
echo "docker $*" >> "$STUB_LOG"
|,
    "systemctl" => ~S{#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
case "$1" in
  is-enabled) [ -e "$STUB_HOMES/on.$2" ] || exit 1 ;;
  enable) touch "$STUB_HOMES/on.$3" ;;
esac
exit 0
}
  }

  defp home(dir, name), do: Path.join([dir, "homes", name])

  defp tmpfiles(dir), do: Path.join(dir, "etc/tmpfiles.d/lagrange-loop-scratch.conf")
  defp units(dir), do: Path.join(dir, "units")
  defp journald(dir), do: Path.join(dir, "journald.conf.d/90-loop-host.conf")

  defp converge(dir, extra \\ %{}, args \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "homes"))
    File.touch!(Path.join(dir, "log"))
    for d <- ["etc/tmpfiles.d", "units", "journald.conf.d"], do: File.mkdir_p!(Path.join(dir, d))
    for a <- @accounts, do: File.mkdir_p!(home(dir, a))

    scratch = Path.join(bin, "lagrange-scratch")
    File.cp!(Path.join(@role, "files/lagrange-scratch"), scratch)
    File.chmod!(scratch, 0o755)

    vars =
      Map.merge(
        %{
          "lagrange_loop_group" => group(),
          "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
          "lagrange_loop_scratch" => scratch,
          "lagrange_loop_scratch_file_owner" => user(),
          "lagrange_loop_scratch_checkout_owner" => user(),
          "lagrange_loop_scratch_tmpfiles" => tmpfiles(dir),
          "lagrange_loop_scratch_units" => units(dir),
          "lagrange_loop_journald_dropin" => journald(dir),
          "lagrange_loop_prepush_owner" => user(),
          "lagrange_loop_owner" => %{"name" => "dev1"},
          "lagrange_loop_claude_accounts" => [%{"name" => "dev2", "user" => "dev2"}],
          "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop"}]
        },
        extra
      )

    play(
      dir,
      vars,
      ~w(accounts_exist.yml scratch.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}],
      args
    )
  end

  defp log(dir), do: File.read!(Path.join(dir, "log"))

  defp age_ago(path, days) do
    stamp = DateTime.utc_now() |> DateTime.add(-days * 86_400) |> Calendar.strftime("%Y%m%d%H%M")
    {_, 0} = System.cmd("touch", ["-t", stamp, path])
  end

  describe "deployment/FR-357/S1" do
    @describetag :local_play
    @tag scenario: "deployment/FR-357/S1"
    test "the tmpfiles rules, the timer per loop account and the journal limit are in place", %{
      tmp_dir: dir
    } do
      {out, 0} = converge(dir)

      rules = File.read!(tmpfiles(dir)) |> String.split("\n", trim: true)

      for rule <- [
            "e /tmp/gl-* - - - 1d",
            "e /tmp/loop-base-* - - - 1d",
            "e #{home(dir, "dev1")}/loops/_wt/* - - - 1d",
            "e #{home(dir, "dev2")}/loops/_wt/* - - - 1d"
          ],
          do: assert(rule in rules, "#{rule} missing from #{inspect(rules)}\n#{out}")

      service = File.read!(Path.join(units(dir), "lagrange-scratch@.service"))
      assert service =~ ~r|ExecStart=\S+/lagrange-as %i \S+/lagrange-scratch .*--image-age 48h|
      assert service =~ "--age-minutes 1440"

      timer = File.read!(Path.join(units(dir), "lagrange-scratch@.timer"))
      assert timer =~ "OnCalendar=*-*-* 05:00:00"
      assert timer =~ "Persistent=true"

      for a <- @accounts,
          do: assert(log(dir) =~ "systemctl enable --now lagrange-scratch@#{a}.timer")

      assert File.read!(journald(dir)) =~ "SystemMaxUse=500M"
    end

    @tag scenario: "deployment/FR-357/S1"
    test "the sweep prunes build cache and images with the age filter", _ do
      script = File.read!(Path.join(@role, "files/lagrange-scratch"))

      for verb <- ["docker builder prune", "docker image prune"] do
        line = script |> String.split("\n") |> Enum.find(&(&1 =~ verb))
        assert line, "no #{verb}"
        assert line =~ ~s|--filter "until=$image_age"|
      end
    end

    @tag scenario: "deployment/FR-357/S1"
    test "the journal limit is the variable's value", %{tmp_dir: dir} do
      {_, 0} = converge(dir, %{"loop_host_journal_max" => "300M"})
      assert File.read!(journald(dir)) =~ "SystemMaxUse=300M"
    end
  end

  describe "deployment/FR-357/S2" do
    @describetag :local_play
    @tag scenario: "deployment/FR-357/S2"
    test "no rule has an age of zero, so a new directory stays", %{tmp_dir: dir} do
      {_, 0} = converge(dir)

      for line <- File.read!(tmpfiles(dir)) |> String.split("\n", trim: true),
          not String.starts_with?(line, "#") and hd(String.split(line)) in ["e", "d"] do
        [_type, _path, _mode, _user, _group, age] = String.split(line)
        assert {days, "d"} = Integer.parse(age)
        assert days >= 1, line
      end
    end

    @tag scenario: "deployment/FR-357/S2"
    test "the Molecule scenario runs the clean over an old and a new directory" do
      verify = File.read!(@verify)
      assert verify =~ "deployment/FR-357/S2"
      assert verify =~ "systemd-tmpfiles --clean"
      assert verify =~ "/tmp/gl-old"
      assert verify =~ "/tmp/gl-new"
    end
  end

  describe "deployment/FR-357/S5" do
    @describetag :local_play
    defp rules(dir),
      do:
        File.read!(tmpfiles(dir))
        |> String.split("\n", trim: true)
        |> Enum.reject(&String.starts_with?(&1, "#"))

    @tag scenario: "deployment/FR-357/S5"
    test "all of /tmp is aged 3 days, with the entries other services own kept", %{tmp_dir: dir} do
      {_, 0} = converge(dir)
      rules = rules(dir)

      assert "d /tmp 1777 root root 3d" in rules

      for kept <-
            ~w(systemd-private-* tmux-* ssh-* snap-private-tmp .X11-unix .ICE-unix .font-unix .XIM-unix .Test-unix),
          do: assert("x /tmp/#{kept}" in rules, kept)

      assert "e /tmp/gl-* - - - 1d" in rules
    end

    @tag scenario: "deployment/FR-357/S5"
    test "the age is the variable's value and an empty one turns the rule off", %{tmp_dir: dir} do
      {_, 0} = converge(dir, %{"loop_host_tmp_age" => "5d"})
      assert "d /tmp 1777 root root 5d" in rules(dir)

      {_, 0} = converge(dir, %{"loop_host_tmp_age" => ""})
      refute Enum.any?(rules(dir), &String.starts_with?(&1, "d /tmp "))
      assert "e /tmp/gl-* - - - 1d" in rules(dir)
    end

    @tag scenario: "deployment/FR-357/S5"
    test "the Molecule scenario cleans an old, a fresh and a private directory under /tmp" do
      verify = File.read!(@verify)

      for part <- [
            "deployment/FR-357/S5",
            "/tmp/dev2-build-x",
            "/tmp/dev2-build-y",
            "/tmp/systemd-private-x"
          ],
          do: assert(verify =~ part)
    end
  end

  describe "deployment/FR-357/S3" do
    @describetag :local_play
    @tag scenario: "deployment/FR-357/S3"
    test "a second converge changes nothing", %{tmp_dir: dir} do
      File.mkdir_p!(Path.join(home(dir, "dev1"), "loops/demo/ops/ansible/.collections"))
      {_, 0} = converge(dir)
      {out, 0} = converge(dir)

      assert out =~ ~r/changed=0\b/, out
    end

    @tag scenario: "deployment/FR-357/S3"
    test "a checkout's installed collections are handed to the loop account", %{tmp_dir: dir} do
      File.mkdir_p!(Path.join(home(dir, "dev1"), "loops/demo/ops/ansible/.collections"))
      {out, 0} = converge(dir)

      assert out =~ "demo/ops/ansible/.collections"
      assert out =~ "belongs to the loop account"
    end
  end

  # The script itself runs, not a play, so this holds on a converged host too.
  @tag scenario: "deployment/FR-9361/S2"
  test "an old base tree, its staging directory, its archive and a killed run's configuration folder go; a new and a held one stay",
       %{
         tmp_dir: dir
       } do
    bin = Path.join(dir, "bin")
    tmp = Path.join(dir, "tmp")
    File.mkdir_p!(bin)
    File.mkdir_p!(Path.join(dir, "home"))
    File.write!(Path.join(bin, "docker"), "#!/bin/sh\n")
    File.chmod!(Path.join(bin, "docker"), 0o755)

    stem = "gatehouse-base-0123456789ab-0123456789ab"
    config = "lagrange-test-config-1"

    for name <- [stem, stem <> ".7", config, "gatehouse-base-held", "gatehouse-base-new"],
        do: File.mkdir_p!(Path.join([tmp, name, "lib"]))

    File.write!(Path.join(tmp, stem <> ".7.tar"), "x")
    for name <- File.ls!(tmp), name != "gatehouse-base-new", do: age_ago(Path.join(tmp, name), 2)

    holder =
      Port.open({:spawn_executable, System.find_executable("cat")}, [
        :binary,
        cd: Path.join(tmp, "gatehouse-base-held/lib")
      ])

    {out, status} =
      System.cmd(Path.join(@role, "files/lagrange-scratch"), [],
        stderr_to_stdout: true,
        env: [
          {"HOME", Path.join(dir, "home")},
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_SCRATCH_TMP", tmp}
        ]
      )

    Port.close(holder)
    assert status == 0, out
    assert Enum.sort(File.ls!(tmp)) == ["gatehouse-base-held", "gatehouse-base-new"]
  end

  describe "deployment/FR-357/S4" do
    @describetag :local_play
    defp sweep(dir, account, env \\ []) do
      System.cmd(
        Path.join(dir, "bin/lagrange-as"),
        ["-n", account, Path.join(dir, "bin/lagrange-scratch"), "--age-minutes", "1440"],
        stderr_to_stdout: true,
        env:
          [
            {"STUB_HOMES", Path.join(dir, "homes")},
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
            {"STUB_LOG", Path.join(dir, "log")},
            {"LAGRANGE_SCRATCH_TMP", Path.join(dir, "tmp")}
          ] ++ env
      )
    end

    defp prepare(dir) do
      {_, 0} = converge(dir)
      File.mkdir_p!(Path.join(dir, "tmp"))

      for a <- @accounts do
        old = Path.join(dir, "tmp/gl-old-#{a}")
        File.mkdir_p!(Path.join(old, "_build"))
        File.write!(Path.join(old, "_build/x"), "x")
        age_ago(old, 2)
        File.mkdir_p!(Path.join(dir, "tmp/gl-new-#{a}"))
        wt = Path.join(home(dir, a), "loops/_wt/old")
        File.mkdir_p!(wt)
        age_ago(wt, 2)
      end
    end

    @tag scenario: "deployment/FR-357/S4"
    test "each account's daily sweep removes its own old directories and keeps the new ones", %{
      tmp_dir: dir
    } do
      prepare(dir)

      for a <- @accounts do
        {out, status} = sweep(dir, a)
        assert status == 0, out
      end

      for a <- @accounts do
        refute File.exists?(Path.join(dir, "tmp/gl-old-#{a}"))
        refute File.exists?(Path.join(home(dir, a), "loops/_wt/old"))
        assert File.dir?(Path.join(dir, "tmp/gl-new-#{a}"))
      end
    end

    @tag scenario: "deployment/FR-357/S4"
    test "the sweep runs gc in each checkout and prunes nothing without a container engine", %{
      tmp_dir: dir
    } do
      prepare(dir)
      File.mkdir_p!(Path.join(home(dir, "dev1"), "loops/demo/.git"))
      File.touch!(Path.join(home(dir, "dev1"), "loops/demo/mix.exs"))
      {_, 0} = sweep(dir, "dev1")

      assert log(dir) =~ "mix lagrange.loop gc in #{home(dir, "dev1")}/loops/demo"
    end

    @tag scenario: "deployment/FR-357/S4"
    test "a path nobody can remove is written to the journal with its owner and the pass goes on",
         %{tmp_dir: dir} do
      prepare(dir)
      locked = Path.join(dir, "tmp/gl-old-dev1/locked")
      File.mkdir_p!(locked)
      File.write!(Path.join(locked, "kept"), "x")
      age_ago(Path.join(dir, "tmp/gl-old-dev1"), 2)
      File.chmod!(locked, 0o555)
      on_exit(fn -> File.chmod(locked, 0o755) end)

      {out, status} = sweep(dir, "dev1")

      assert status == 1, out
      assert out =~ ~r/<4>lagrange-scratch: cannot remove \S+ \(owner #{user()}/
      refute File.exists?(Path.join(home(dir, "dev1"), "loops/_wt/old"))
    end
  end
end
