defmodule Gatehouse.PersonRunTest do
  # protects: coding-loop/FR-10302, a change's person steps run for an operator only under
  # the recorded standing grant, the commit's Approved-By names it and the head is pushed
  # guards: Gatehouse.Person.Run, Mix.Tasks.Gatehouse.Person
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Config
  alias Mix.Tasks.Gatehouse.Person

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @git_env [
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"},
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@t"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@t"}
  ]

  defp git(args, cd) do
    {out, 0} = System.cmd("git", args, cd: cd, stderr_to_stdout: true, env: @git_env)
    String.trim(out)
  end

  defp stub(bin, name, body) do
    File.write!(Path.join(bin, name), "#!/bin/sh\n" <> body <> "\n")
    File.chmod!(Path.join(bin, name), 0o755)
  end

  setup %{tmp_dir: dir} do
    remote = Path.join(dir, "remote.git")
    repo = Path.join(dir, "product")
    bin = Path.join(dir, "bin")
    calls = Path.join(dir, "calls")
    change = Path.join(repo, "openspec/changes/c1")
    git(~w(init -q --bare --initial-branch=main #{remote}), dir)
    git(~w(init -q --initial-branch=main #{repo}), dir)
    File.mkdir_p!(Path.join(change, "person"))
    File.write!(Path.join(change, "tasks.md"), "- [x] 1.1 done\n")

    File.write!(
      Path.join(change, "person/001-step.md"),
      "Recommended: run it\nBlast-radius: contained\nCommand: mix person.step c1\n\n# Do it\n"
    )

    git(~w(add -A), repo)
    git(~w(commit -q -m base), repo)
    git(["remote", "add", "origin", remote], repo)
    git(~w(push -q origin main), repo)

    File.mkdir_p!(bin)
    stub(bin, "mix", ~s(echo "mix $*" >> '#{calls}'))
    stub(bin, "openspec", ~s(echo "openspec $*" >> '#{calls}'\necho archived > archived.txt))

    Config.put_scoped(
      :env,
      Map.new([
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"GATEHOUSE_ACTOR", nil},
        {"XDG_CONFIG_HOME", Path.join(dir, "xdg")} | @git_env
      ])
    )

    Config.put_scoped(:root, repo)
    %{repo: repo, remote: remote, calls: calls, dir: dir}
  end

  defp estate!(dir, repo, delegate) do
    file = Path.join(dir, "platform.exs")

    File.write!(file, """
    %{
      version: 1,
      hosts: %{"h" => [address: "a", user: "u"]},
      repos: %{"product" => [role: :product, dir: #{inspect(repo)}#{delegate}]}
    }
    """)

    Config.put_scoped(:env, Map.put(Config.override(:env), "LAGRANGE_ESTATE", file))
  end

  defp person(args, _repo) do
    me = self()

    out =
      capture_io(fn ->
        status =
          try do
            Person.run(args)
            0
          catch
            :exit, {:shutdown, status} -> status
          end

        send(me, {:status, status})
      end)

    assert_received {:status, status}
    {out <> Enum.join(shell(), "\n"), status}
  end

  defp shell do
    receive do
      {:mix_shell, _kind, [line]} -> [line | shell()]
    after
      0 -> []
    end
  end

  test "with no grant recorded the run is refused and nothing runs", ctx do
    estate!(ctx.dir, ctx.repo, "")

    {out, 2} = person(~w(run c1), ctx.repo)

    assert out =~ "no standing grant recorded", out
    refute File.exists?(ctx.calls)
  end

  test "a dry run names the steps and the grant and runs nothing", ctx do
    estate!(ctx.dir, ctx.repo, ", person_delegate: [to: :orchestrator, grant: 32]")

    {out, 0} = person(~w(run c1 --file person/001-step.md --dry-run), ctx.repo)

    assert out =~ "standing grant 32", out
    assert out =~ "check mix person.step c1", out
    assert out =~ "push origin HEAD:main", out
    refute File.exists?(ctx.calls)
  end

  test "under the grant the steps run, the commit names it and main is pushed", ctx do
    estate!(ctx.dir, ctx.repo, ", person_delegate: [to: :orchestrator, grant: 32]")

    {out, 0} = person(~w(run c1 --file person/001-step.md), ctx.repo)

    assert out =~ "ok 8/8", out

    assert File.read!(ctx.calls) |> String.split("\n", trim: true) == [
             "mix person.step c1",
             "mix gatehouse.openspec.archive_ready c1",
             "openspec archive c1 --yes",
             "mix gatehouse.openspec.archive_index --write",
             "mix gatehouse.openspec.check"
           ]

    body = git(~w(log -1 --format=%B main), ctx.remote)
    assert body =~ "c1: archive", body
    assert body =~ "Approved-By: person (standing grant 32)", body
    assert git(~w(show --stat --format= main), ctx.remote) =~ "archived.txt"
  end
end
