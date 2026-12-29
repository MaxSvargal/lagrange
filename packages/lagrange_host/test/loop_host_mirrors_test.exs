# protects: a loop host keeps one group-shared bare mirror per repository, trusts each by its exact path, converges an existing mirror without touching its refs, warns about an empty one, fills an empty seeded one from the workstation's checkout, and forwards every push of a row with `forward:` in the background (deployment/FR-250/S1, S3, deployment/FR-303/S1 to S3, deployment/FR-436/S1)
# protects: deployment/FR-443 the forward holds main while the mirror's green names another commit
# protects: deployment/FR-2021 the forward log holds one line per forward and the changed or refused refs, bounded at 10 MB and one old copy
defmodule LagrangeHost.LoopHostMirrorsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp group, do: "id" |> System.cmd(["-gn"]) |> elem(0) |> String.trim()
  defp user, do: "id" |> System.cmd(["-un"]) |> elem(0) |> String.trim()

  defp converge(dir, repos) do
    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_loop_group" => group(),
            "lagrange_loop_owner" => %{"name" => user()},
            "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
            "lagrange_loop_mirror_owner" => user(),
            "lagrange_loop_key_owner" => user(),
            "lagrange_loop_mirror_root_group" => group(),
            "lagrange_loop_repos" => repos
          },
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "loop_host",
                "tasks_from" => "mirrors.yml"
              }
            }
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
        {"GIT_CONFIG_GLOBAL", Path.join(dir, "gitconfig.global")},
        {"LAGRANGE_REPO_ROOT", dir}
      ]
    )
  end

  defp git(args, opts \\ []) do
    {out, 0} =
      System.cmd("git", args,
        stderr_to_stdout: true,
        env:
          [
            {"GIT_CONFIG_GLOBAL", "/dev/null"},
            {"GIT_AUTHOR_NAME", "t"},
            {"GIT_AUTHOR_EMAIL", "t@t"},
            {"GIT_COMMITTER_NAME", "t"},
            {"GIT_COMMITTER_EMAIL", "t@t"}
          ] ++ (opts[:env] || []),
        cd: opts[:cd] || "."
      )

    out
  end

  @repos [%{"name" => "demo", "branch" => "develop"}]

  describe "deployment/FR-250/S1" do
    @describetag scenario: "deployment/FR-250/S1"

    test "a mirror is created shared with the group and trusted by its exact path, and a second converge changes nothing",
         %{tmp_dir: dir} do
      {out, 0} = converge(dir, @repos)
      mirror = Path.join(dir, "srv/git/demo.git")

      assert File.exists?(Path.join(mirror, "HEAD")), out

      assert git(~w(config --file config --get core.sharedRepository), cd: mirror) =~
               ~r/^(group|1|true)$/m

      trusted = File.read!(Path.join(dir, "gitconfig"))
      assert trusted =~ "directory = #{mirror}"
      refute trusted =~ "directory = *"

      {out, 0} = converge(dir, @repos)
      assert out =~ "changed=0", out
    end

    test "an existing mirror made without sharing converges and keeps its refs", %{tmp_dir: dir} do
      mirror = Path.join(dir, "srv/git/demo.git")
      work = Path.join(dir, "work")
      File.mkdir_p!(Path.dirname(mirror))
      git(~w(init --bare --initial-branch=develop #{mirror}))
      git(~w(init --initial-branch=develop #{work}))
      git(~w(commit --allow-empty -m first), cd: work)
      git(~w(push #{mirror} develop), cd: work)
      before = git(~w(for-each-ref), cd: mirror)
      assert before =~ "refs/heads/develop"

      {out, 0} = converge(dir, @repos)

      assert git(~w(for-each-ref), cd: mirror) == before, out
      assert git(~w(config --file config --get core.sharedRepository), cd: mirror) =~ "group"
      {dirs, 0} = System.cmd("find", [mirror, "-type", "d", "!", "-perm", "-2000"])
      assert dirs == "", dirs
      refute out =~ "holds no branch yet", out
    end
  end

  describe "deployment/FR-250/S3" do
    @describetag scenario: "deployment/FR-250/S3"

    test "an empty mirror draws a warning naming the push, and the run ends 0", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @repos)

      assert out =~ "holds no branch yet", out
      assert out =~ "git push", out
      assert out =~ "develop", out
    end
  end

  describe "deployment/FR-436/S1" do
    @describetag scenario: "deployment/FR-436/S1"

    test "an empty seeded mirror gets the seed ref as its branch, a filled one is left alone",
         %{tmp_dir: dir} do
      work = seed_work(dir)
      git(~w(update-ref refs/remotes/server/main HEAD), cd: work)
      seeded = git(~w(rev-parse HEAD), cd: work) |> String.trim()
      row = hd(@repos) |> Map.merge(%{"seed" => "work", "seed_ref" => "refs/remotes/server/main"})

      {out, 0} = converge(dir, [row])
      mirror = Path.join(dir, "srv/git/demo.git")

      assert heads(mirror) == %{"refs/heads/develop" => seeded}, out
      refute out =~ "holds no branch yet", out

      git(~w(commit --allow-empty -m second), cd: work)
      git(~w(update-ref refs/remotes/server/main HEAD), cd: work)
      {out, 0} = converge(dir, [row])
      assert heads(mirror) == %{"refs/heads/develop" => seeded}, out
      assert out =~ "changed=0", out
    end
  end

  defp seed_work(dir) do
    work = Path.join(dir, "work")
    git(~w(init --initial-branch=develop #{work}))
    git(~w(commit --allow-empty -m first), cd: work)
    work
  end

  defp heads(repo) do
    format = "--format=%(refname)=%(objectname)"
    {out, _} = System.cmd("git", ["for-each-ref", format, "refs/heads"], cd: repo)
    out |> String.split("\n", trim: true) |> Map.new(&List.to_tuple(String.split(&1, "=")))
  end

  defp eventually(fun, tries \\ 200) do
    cond do
      fun.() -> :ok
      tries == 0 -> flunk("the forward did not arrive")
      true -> Process.sleep(100) && eventually(fun, tries - 1)
    end
  end

  defp forward_log(mirror) do
    case File.read(Path.join(mirror, "forward.log")) do
      {:ok, log} -> log
      _ -> ""
    end
  end

  defp forward_row(dir, target) do
    key = Path.join(dir, "keys/lagrange_forward")
    File.mkdir_p!(Path.dirname(key))
    if not File.exists?(key), do: File.write!(key, "not a key\n")
    hd(@repos) |> Map.put("forward", target) |> Map.put("forward_key", key)
  end

  describe "deployment/FR-303/S1" do
    @describetag scenario: "deployment/FR-303/S1"

    test "the pushed heads and a deletion reach the forward target and the log names each ref",
         %{tmp_dir: dir} do
      target = Path.join(dir, "github/demo.git")
      git(~w(init --bare --initial-branch=main #{target}))
      {out, 0} = converge(dir, [forward_row(dir, target)])
      mirror = Path.join(dir, "srv/git/demo.git")
      work = seed_work(dir)

      git(~w(push #{mirror} develop:main develop:green develop:topic), cd: work)

      eventually(fn ->
        Map.keys(heads(target)) == ~w(refs/heads/green refs/heads/main refs/heads/topic)
      end)

      git(~w(push #{mirror} :topic), cd: work)
      eventually(fn -> Map.keys(heads(target)) == ~w(refs/heads/green refs/heads/main) end)

      assert heads(target) == Map.delete(heads(mirror), "refs/heads/develop"), out
      log = forward_log(mirror)
      for ref <- ~w(main green topic), do: assert(log =~ "refs/heads/#{ref}", log)

      {out, 0} = converge(dir, [forward_row(dir, target)])
      assert out =~ "changed=0", out
    end
  end

  describe "deployment/FR-303/S2" do
    @describetag scenario: "deployment/FR-303/S2"

    test "a refused forward accepts the push at once and the next push forwards every head",
         %{tmp_dir: dir} do
      target = Path.join(dir, "github/demo.git")
      git(~w(init --bare --initial-branch=main #{target}))
      gate = Path.join(dir, "gate")
      refuse = Path.join(target, "hooks/pre-receive")

      File.write!(refuse, """
      #!/bin/sh
      i=0
      while [ ! -e '#{gate}' ] &&[ $i -lt 300 ]; do sleep 0.1; i=$((i + 1)); done
      echo refused >&2
      exit 1
      """)

      File.chmod!(refuse, 0o755)
      {_, 0} = converge(dir, [forward_row(dir, target)])
      mirror = Path.join(dir, "srv/git/demo.git")
      work = seed_work(dir)

      push = Task.async(fn -> git(~w(push #{mirror} develop:main), cd: work) end)
      assert {:ok, _} = Task.yield(push, 10_000) || Task.shutdown(push)
      File.touch!(gate)
      eventually(fn -> forward_log(mirror) =~ "declined" end)
      assert forward_log(mirror) =~ "refs/heads/main"
      assert heads(target) == %{}

      File.rm!(refuse)
      git(~w(push #{mirror} develop:next), cd: work)

      eventually(fn -> Map.keys(heads(target)) == ~w(refs/heads/main refs/heads/next) end)
    end
  end

  describe "deployment/FR-303/S3" do
    @describetag scenario: "deployment/FR-303/S3"

    test "a row without forward gets no hook and its push forwards nothing", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @repos)
      mirror = Path.join(dir, "srv/git/demo.git")
      work = seed_work(dir)

      git(~w(push #{mirror} develop:main), cd: work)

      refute File.exists?(Path.join(mirror, "hooks/post-receive")), out
      refute File.exists?(Path.join(mirror, "forward.log"))
    end
  end

  describe "deployment/FR-303 forward key" do
    @describetag scenario: "deployment/FR-303/S1"

    test "the forward key stays 0640 for the loop group and is used alone; a missing key skips the forward",
         %{tmp_dir: dir} do
      target = Path.join(dir, "github/demo.git")
      git(~w(init --bare --initial-branch=main #{target}))
      row = forward_row(dir, "ssh://forward.invalid" <> target)
      key = row["forward_key"]
      File.chmod!(key, 0o600)
      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)
      calls = Path.join(dir, "ssh.calls")

      File.write!(Path.join(bin, "ssh"), """
      #!/bin/sh
      echo "$*" >> '#{calls}'
      for last; do :; done
      exec sh -c "$last"
      """)

      File.chmod!(Path.join(bin, "ssh"), 0o755)
      {out, 0} = converge(dir, [row])

      stat = File.stat!(key)
      assert Bitwise.band(stat.mode, 0o777) == 0o640, out
      assert File.read!(key) == "not a key\n"
      {gid, 0} = System.cmd("id", ["-g"])
      assert stat.gid == String.to_integer(String.trim(gid))

      mirror = Path.join(dir, "srv/git/demo.git")
      work = seed_work(dir)
      path = [{"PATH", bin <> ":" <> System.get_env("PATH")}]

      git(~w(push #{mirror} develop:main), cd: work, env: path)
      eventually(fn -> Map.keys(heads(target)) == ~w(refs/heads/main) end)
      assert File.read!(calls) =~ "-i #{key} -o IdentitiesOnly=yes -o BatchMode=yes"
      assert File.read!(calls) =~ "forward.invalid"

      File.rm!(key)
      git(~w(push #{mirror} develop:next), cd: work, env: path)
      eventually(fn -> forward_log(mirror) =~ "no key at #{key}" end)
      assert Map.keys(heads(mirror)) == ~w(refs/heads/main refs/heads/next)
      assert Map.keys(heads(target)) == ~w(refs/heads/main)
    end
  end

  describe "deployment/FR-443/S1" do
    @describetag scenario: "deployment/FR-443/S1"

    test "deployment/FR-443/S1 a main pushed past green is held while the other heads go out",
         %{tmp_dir: dir} do
      target = Path.join(dir, "github/demo.git")
      git(~w(init --bare --initial-branch=main #{target}))
      {out, 0} = converge(dir, [forward_row(dir, target)])
      mirror = Path.join(dir, "srv/git/demo.git")
      work = seed_work(dir)
      g = String.trim(git(~w(rev-parse develop), cd: work))

      # The hook forwards in the foreground with LAGRANGE_FORWARD_WAIT, so each push returns after it.
      wait = [env: [{"LAGRANGE_FORWARD_WAIT", "1"}], cd: work]

      git(~w(push #{mirror} develop:main develop:green), wait)
      assert heads(target)["refs/heads/main"] == g, forward_log(mirror)

      git(~w(commit --allow-empty -m child), cd: work)
      child = String.trim(git(~w(rev-parse develop), cd: work))
      git(~w(push #{mirror} develop:main), wait)
      git(~w(push #{mirror} develop:lane/a), wait)

      assert heads(target)["refs/heads/lane/a"] == child, forward_log(mirror)
      assert forward_log(mirror) =~ "main held at #{child}: green at #{g}"
      assert heads(target)["refs/heads/main"] == g, out
      assert heads(target)["refs/heads/green"] == g
      assert heads(mirror)["refs/heads/main"] == child
    end
  end

  defp records(log) do
    log
    |> String.split("\n", trim: true)
    |> Enum.chunk_while(
      [],
      fn line, acc ->
        if line =~ ~r/^\S+Z forward to / and acc != [],
          do: {:cont, Enum.reverse(acc), [line]},
          else: {:cont, [line | acc]}
      end,
      &{:cont, Enum.reverse(&1), []}
    )
  end

  describe "deployment/FR-2021/S1" do
    @describetag scenario: "deployment/FR-2021/S1"

    test "a forward logs one summary line and the refs it changed, and an up-to-date ref leaves no line",
         %{tmp_dir: dir} do
      target = Path.join(dir, "github/demo.git")
      git(~w(init --bare --initial-branch=main #{target}))
      {_, 0} = converge(dir, [forward_row(dir, target)])
      mirror = Path.join(dir, "srv/git/demo.git")
      work = seed_work(dir)
      wait = [env: [{"LAGRANGE_FORWARD_WAIT", "1"}], cd: work]

      git(~w(push #{mirror} develop:main develop:green), wait)
      git(~w(push #{mirror} develop:topic), wait)

      assert [first, second] = records(forward_log(mirror))
      assert hd(first) =~ ~r/^\S+Z forward to #{target} pushed=2 rejected=0 exit=0$/
      assert hd(second) =~ ~r/^\S+Z forward to #{target} pushed=1 rejected=0 exit=0$/
      assert [_, topic] = second
      assert topic =~ ~r/^\*\trefs\/heads\/topic:refs\/heads\/topic\t/
    end
  end

  describe "deployment/FR-2021/S2" do
    @describetag scenario: "deployment/FR-2021/S2"

    test "a rejected ref leaves its line and the count", %{tmp_dir: dir} do
      target = Path.join(dir, "github/demo.git")
      git(~w(init --bare --initial-branch=main #{target}))
      refuse = Path.join(target, "hooks/update")

      File.write!(refuse, """
      #!/bin/sh
      [ "$1" != refs/heads/main ]
      """)

      File.chmod!(refuse, 0o755)
      {_, 0} = converge(dir, [forward_row(dir, target)])
      mirror = Path.join(dir, "srv/git/demo.git")
      work = seed_work(dir)

      git(~w(push #{mirror} develop:main develop:topic),
        env: [{"LAGRANGE_FORWARD_WAIT", "1"}],
        cd: work
      )

      assert [[summary | lines]] = records(forward_log(mirror))
      assert summary =~ ~r/ pushed=1 rejected=1 exit=1$/
      assert Enum.any?(lines, &(&1 =~ ~r/^!\trefs\/heads\/main:refs\/heads\/main\t/))
      assert Enum.any?(lines, &(&1 =~ ~r/^\*\trefs\/heads\/topic:/))
      assert heads(target) |> Map.keys() == ~w(refs/heads/topic)
    end
  end

  describe "deployment/FR-2021/S3" do
    @describetag scenario: "deployment/FR-2021/S3"

    test "a log past 10 MB keeps its newest 10 MB as the one old copy and starts again",
         %{tmp_dir: dir} do
      target = Path.join(dir, "github/demo.git")
      git(~w(init --bare --initial-branch=main #{target}))
      {_, 0} = converge(dir, [forward_row(dir, target)])
      mirror = Path.join(dir, "srv/git/demo.git")
      log = Path.join(mirror, "forward.log")
      File.write!(Path.join(mirror, "forward.log.1"), "older copy\n")
      File.write!(log, ["oldest\n", String.duplicate("x", 10 * 1024 * 1024), "newest\n"])
      work = seed_work(dir)

      git(~w(push #{mirror} develop:main), env: [{"LAGRANGE_FORWARD_WAIT", "1"}], cd: work)

      old = File.read!(Path.join(mirror, "forward.log.1"))
      assert byte_size(old) == 10 * 1024 * 1024
      assert String.ends_with?(old, "newest\n")
      refute old =~ "older copy"
      assert [[summary, _main]] = records(File.read!(log))
      assert summary =~ " pushed=1 rejected=0 exit=0"
    end
  end
end
