defmodule LagrangeHost.LoopGitInsteadofTest do
  @moduledoc "`deployment/FR-302`: a loop repository row's `git_insteadof`, resolved to its mirror."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @tasks Path.join(LagrangeHost.package_roles(), "loop_host/tasks/git_insteadof.yml")
  @https "https://forge.example/acme/lagrange.git"
  @ssh "git@forge.example:acme/lagrange.git"

  defp converge(dir, urls) do
    stub = Path.join(dir, "lagrange-as")
    File.write!(stub, ~s(#!/bin/sh\nshift\nu=$1\nshift\nHOME="#{dir}/home/$u" exec "$@"\n))
    File.chmod!(stub, 0o755)
    for user <- ~w(dev1 dev2), do: File.mkdir_p!(Path.join([dir, "home", user]))

    lagrange =
      if urls == [],
        do: %{"name" => "lagrange"},
        else: %{"name" => "lagrange", "git_insteadof" => urls}

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars:
        lagrange_loop_repos: #{JSON.encode!([lagrange, %{"name" => "resher"}])}
        lagrange_loop_owner: {name: dev1}
        lagrange_loop_pool_users: [dev2]
        lagrange_loop_mirror_root: #{dir}/git
        lagrange_loop_as: #{stub}
        lagrange_loop_insteadof_file: #{dir}/etc/lagrange-loop.gitconfig
        lagrange_loop_prepush_owner: "#{"id" |> System.cmd(["-un"]) |> elem(0) |> String.trim()}"
      tasks:
        - ansible.builtin.file: {path: "#{dir}/etc", state: directory}
          changed_when: false
        - ansible.builtin.import_tasks: #{@tasks}
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml),
        cd: dir,
        stderr_to_stdout: true,
        env: [{"ANSIBLE_NOCOLOR", "1"}, {"PYTHONDONTWRITEBYTECODE", "1"}]
      )

    assert status == 0, out
    [_, n] = Regex.run(~r/localhost\s+: ok=\d+\s+changed=(\d+)/, out)
    String.to_integer(n)
  end

  defp resolved(dir, user, url) do
    {out, 0} =
      System.cmd("git", ["ls-remote", "--get-url", url],
        cd: dir,
        env: [{"HOME", Path.join([dir, "home", user])}, {"GIT_CONFIG_NOSYSTEM", "1"}]
      )

    String.trim(out)
  end

  describe "deployment/FR-302/S1" do
    @describetag scenario: "deployment/FR-302/S1"
    @describetag subject: "deployment/FR-302/S1"

    test "a listed url resolves to the mirror of the repository it names, for the owner and the pool",
         %{tmp_dir: dir} do
      mirror = Path.join(dir, "git/lagrange.git")

      assert converge(dir, [@https]) > 0
      for user <- ~w(dev1 dev2), do: assert(resolved(dir, user, @https) == mirror)
      assert resolved(dir, "dev1", @ssh) == @ssh

      assert converge(dir, [@https]) == 0

      assert converge(dir, [@ssh]) > 0
      assert resolved(dir, "dev2", @ssh) == mirror
      assert resolved(dir, "dev2", @https) == @https

      assert converge(dir, []) > 0
      for user <- ~w(dev1 dev2), do: assert(resolved(dir, user, @ssh) == @ssh)
    end
  end

  describe "deployment/FR-302/S2" do
    @describetag scenario: "deployment/FR-302/S2"
    @describetag subject: "deployment/FR-302/S2"

    defp check(urls) do
      LagrangeHost.LoopRows.check(
        %{"name" => "dev1"},
        nil,
        [%{"name" => "resher", "git_insteadof" => urls}, %{"name" => "lagrange"}],
        [],
        "loop.yml"
      )
    end

    test "a url naming no repository row, holding a password, or not a list is refused" do
      for {urls, words} <- [
            {["https://forge.example/acme/shop.git"], ["resher", "shop", "no repository row"]},
            {["ssh://bot:hunter2@forge.example/acme/lagrange.git"], ["resher", "password"]},
            {@https, ["resher", "git_insteadof"]},
            {[42], ["resher", "git_insteadof"]}
          ] do
        assert {:error, message} = check(urls)
        for word <- words, do: assert(message =~ word, message)
        refute message =~ "hunter2"
      end
    end

    test "urls naming a repository row pass" do
      assert {:ok, _rows} = check([@https, @ssh])
    end
  end
end
