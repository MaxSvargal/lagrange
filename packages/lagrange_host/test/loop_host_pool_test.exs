# protects: one owner holds a checkout of every repository row and each Claude account gets a 0700 directory, its plugins and a sign-in notice (deployment/FR-264/S1); a listed retired account's units stop once its running work ends and its data stays, a wait that runs out or a silent user manager fails the converge, and the owner listed as retired is refused; a live loop and an agent turn are waited for after a pause, and only the units found are stopped; a retired account a pool row names as user keeps its engine (deployment/FR-265/S1 to S5); a pool row naming another user writes no directory, a sudoers rule for lagrange-as alone, and the checkouts and the rehearsal directory shared with the loop group, a later converge changing only the entries not shared yet (deployment/FR-264/S3); a shared directory three levels down is not entered and an unshared one is repaired (deployment/FR-2635/S1, S2)
defmodule LagrangeHost.LoopHostPoolTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  describe "deployment/FR-264/S1" do
    @describetag scenario: "deployment/FR-264/S1"
    @describetag :local_play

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

    test "a Claude account directory no row names any more is removed, other directories stay",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      config = Path.join(home(dir, "dev1"), ".config/lagrange")
      stale = Path.join(config, "claude/dev3")
      kept = Path.join(config, "claude/dev2")
      other = Path.join(config, "other")

      for path <- [stale, kept, other] do
        File.mkdir_p!(path)
        File.write!(Path.join(path, "settings.json"), "{}\n")
      end

      opts = [claude: [%{"name" => "dev1"}, %{"name" => "dev2"}]]
      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)

      refute File.exists?(stale), out
      assert File.exists?(Path.join(kept, "settings.json")), out
      assert File.exists?(Path.join(other, "settings.json")), out

      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)
      assert out =~ "changed=0", out
    end
  end

  describe "deployment/FR-264/S3" do
    @describetag scenario: "deployment/FR-264/S3"
    @describetag :local_play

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
        owner = Bitwise.bsr(Bitwise.band(stat.mode, 0o700), 3)
        assert Bitwise.band(stat.mode, owner) == owner, path
        if stat.type == :directory, do: assert(Bitwise.band(stat.mode, 0o2000) != 0, path)
      end

      assert git(~w(-C #{clone(dir, "dev1")} config core.sharedRepository)) == "group"

      assert File.read!(Path.join(dir, "log")) =~
               "setfacl -m g:#{group()}:x #{home(dir, "dev1")}\n"

      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)
      assert out =~ "changed=0", out
      assert snapshot(home(dir, "dev2")) == before
    end

    test "a converge over shared checkouts changes only the entries that are not shared yet",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)

      write_bins(dir, %{
        "chmod" => ~S'#!/bin/sh
echo "chmod $*" >> "$STUB_LOG"
for c in /bin/chmod /usr/bin/chmod; do [ -x "$c" ] && exec "$c" "$@"; done
exit 127
',
        "chgrp" => ~S'#!/bin/sh
echo "chgrp $*" >> "$STUB_LOG"
for c in /usr/bin/chgrp /bin/chgrp; do [ -x "$c" ] && exec "$c" "$@"; done
exit 127
'
      })

      opts = [claude: [%{"name" => "dev1"}, %{"user" => "dev2"}]]
      {_, 0} = converge(dir, %{"name" => "dev1"}, opts)

      loops = Path.dirname(clone(dir, "dev1"))
      many = Path.join(clone(dir, "dev1"), "many")
      File.mkdir_p!(many)
      File.chmod!(many, 0o2775)

      for n <- 1..200 do
        path = Path.join(many, "f#{n}")
        File.write!(path, "")
        File.chmod!(path, 0o664)
      end

      odd = Path.join(many, "odd")
      File.write!(odd, "")
      File.chmod!(odd, 0o600)
      exec = Path.join(many, "exec")
      File.write!(exec, "")
      File.chmod!(exec, 0o760)
      flat = Path.join(clone(dir, "dev1"), "flat")
      File.mkdir_p!(flat)
      File.chmod!(flat, 0o770)

      log = Path.join(dir, "log")
      File.write!(log, "")
      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)

      touched = fn ->
        for line <- String.split(File.read!(log), "\n", trim: true),
            [tool, arg | paths] = String.split(line, " "),
            tool in ~w(chmod chgrp),
            path <- paths,
            String.starts_with?(path, loops),
            into: MapSet.new(),
            do: {tool, arg, path}
      end

      assert touched.() ==
               MapSet.new([
                 {"chmod", "g+r", odd},
                 {"chmod", "g+w", odd},
                 {"chmod", "g+x", exec},
                 {"chmod", "g+s", flat}
               ]),
             out

      assert Bitwise.band(File.stat!(odd).mode, 0o060) == 0o060
      assert Bitwise.band(File.stat!(exec).mode, 0o070) == 0o070
      assert Bitwise.band(File.stat!(flat).mode, 0o2000) != 0

      File.write!(log, "")
      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)
      assert out =~ "changed=0", out
      assert touched.() == MapSet.new(), out
    end

    test "the rehearsal directory lagrange-rehearse clones into is shared with the group like the checkouts",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)

      # A rehearsal root a loop wrote before the converge shared it: a clone and a slot
      # in the account's own group, without group write or set-group-ID.
      rehearse = Path.join(home(dir, "dev1"), "rehearse")
      clone = Path.join(rehearse, "demo")
      git(~w(init -q #{clone}))
      slot = Path.join(rehearse, "_loop/slots/demo-1a2b3c4d/5")
      File.mkdir_p!(slot)
      File.chmod!(slot, 0o755)
      file = Path.join(slot, "a.ex")
      File.write!(file, "")
      File.chmod!(file, 0o644)

      opts = [claude: [%{"name" => "dev1"}, %{"user" => "dev2"}]]
      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)

      {gid, 0} = System.cmd("id", ["-g"])
      gid = String.to_integer(String.trim(gid))

      for path <- [rehearse | tree(rehearse)] do
        stat = File.stat!(path)
        assert stat.gid == gid, path
        owner = Bitwise.bsr(Bitwise.band(stat.mode, 0o700), 3)
        assert Bitwise.band(stat.mode, owner) == owner, path
        if stat.type == :directory, do: assert(Bitwise.band(stat.mode, 0o2000) != 0, path)
      end

      assert Bitwise.band(File.stat!(slot).mode, 0o2070) == 0o2070, out
      assert Bitwise.band(File.stat!(file).mode, 0o060) == 0o060, out
      assert git(~w(-C #{clone} config core.sharedRepository)) == "group"

      {out, 0} = converge(dir, %{"name" => "dev1"}, opts)
      assert out =~ "changed=0", out
    end

    test "a missing rehearsal directory is made shared with the group", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      rehearse = Path.join(home(dir, "dev1"), "rehearse")
      refute File.exists?(rehearse)

      {out, 0} =
        converge(dir, %{"name" => "dev1"}, claude: [%{"name" => "dev1"}, %{"user" => "dev2"}])

      assert %File.Stat{type: :directory, mode: mode} = File.stat!(rehearse)
      assert Bitwise.band(mode, 0o2070) == 0o2070, out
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

  defp running(dir, calls) do
    File.mkdir_p!(Path.join(dir, "homes"))

    for unit <- ~w(lagrange-green.path docker.service),
        do: File.touch!(Path.join([dir, "homes", "on.dev2.#{unit}"]))

    File.write!(Path.join([dir, "homes", "run.dev2.docker.service"]), "")
    File.write!(Path.join([dir, "homes", "run.dev2.lagrange-green.service"]), "#{calls}")
  end

  describe "deployment/FR-265/S1" do
    @describetag scenario: "deployment/FR-265/S1"
    @describetag :local_play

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
    @describetag :local_play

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
    @describetag :local_play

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
    @describetag :local_play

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
    @describetag :local_play

    test "the owner listed as retired fails the converge before any task changes the host",
         %{tmp_dir: dir} do
      seed_mirror(dir)

      {out, 2} = converge(dir, %{"name" => "dev1"}, retired: ["dev1"], tasks: ["main.yml"])

      assert out =~ ~r/lagrange_loop_retired names the loop owner dev1/, out
      assert File.read!(Path.join(dir, "log")) == "", out
      refute File.exists?(home(dir, "dev1")), out
    end
  end

  # The sharing task's own script, run as this test's user over a shared tree whose checkout `demo` holds `a/b/c`:
  # every directory shared but `b`, which has MODE, and `c` a 0644 file. No converge: a play refuses a converged host.
  defp deep_drift(dir, mode) do
    shared = Path.join(dir, "loops")
    b = Path.join(shared, "demo/a/b")
    File.mkdir_p!(b)
    for d <- [shared, Path.join(shared, "demo"), Path.dirname(b)], do: File.chmod!(d, 0o2775)
    File.chmod!(b, mode)
    c = Path.join(b, "c")
    File.write!(c, "")
    File.chmod!(c, 0o644)

    task =
      LagrangeHost.package_roles()
      |> Path.join("loop_host/tasks/repo.yml")
      |> YamlElixir.read_from_file!()
      |> Enum.find(&(&1["name"] =~ "rehearsal directory are shared with the loop group"))

    [script, "sh" | _] =
      task["ansible.builtin.command"]["argv"] |> Enum.drop_while(&(&1 != "-c")) |> tl()

    args = [group(), Path.join(dir, "elsewhere"), shared, Path.join(shared, "demo")]
    {out, 0} = System.cmd("sh", ["-c", script, "sh" | args], stderr_to_stdout: true)
    {b, c, out}
  end

  defp mode(path), do: Bitwise.band(File.stat!(path).mode, 0o7777)

  describe "deployment/FR-2635/S1" do
    @describetag scenario: "deployment/FR-2635/S1"

    test "a settled directory three levels down is not entered", %{tmp_dir: dir} do
      {_, c, out} = deep_drift(dir, 0o2775)

      assert mode(c) == 0o644, out
      assert out == ""
    end
  end

  describe "deployment/FR-2635/S2" do
    @describetag scenario: "deployment/FR-2635/S2"

    test "an unshared directory three levels down is entered and repaired", %{tmp_dir: dir} do
      {b, c, out} = deep_drift(dir, 0o755)

      assert mode(b) == 0o2775, out
      assert mode(c) == 0o664, out
      assert out =~ "changed: #{Path.join(dir, "loops")} is shared with #{group()}"
    end
  end
end
