# protects: a loop host keeps one group-shared bare mirror per repository, trusts each by its exact path, converges an existing mirror without touching its refs, warns about an empty one, and forwards every push of a row with `forward:` in the background (deployment/FR-250/S1, S3, deployment/FR-303/S1 to S3)
defmodule LagrangeHost.LoopHostMirrorsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag :tmp_dir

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
            "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
            "lagrange_loop_mirror_owner" => user(),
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
        {"GIT_CONFIG_GLOBAL", Path.join(dir, "gitconfig.global")}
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

  describe "deployment/FR-303/S1" do
    @describetag scenario: "deployment/FR-303/S1"

    test "the pushed heads and a deletion reach the forward target and the log names each ref",
         %{tmp_dir: dir} do
      target = Path.join(dir, "github/demo.git")
      git(~w(init --bare --initial-branch=main #{target}))
      {out, 0} = converge(dir, [Map.put(hd(@repos), "forward", target)])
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

      {out, 0} = converge(dir, [Map.put(hd(@repos), "forward", target)])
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
      {_, 0} = converge(dir, [Map.put(hd(@repos), "forward", target)])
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
end
