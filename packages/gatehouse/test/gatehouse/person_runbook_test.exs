defmodule Gatehouse.PersonRunbookTest do
  # protects: coding-loop/FR-472, a runbook's steps run in order and stop at the first failure,
  # each logged with its exit, and a commit step keeps its trailers in one paragraph
  # guards: Gatehouse.Person.Runbook, Mix.Tasks.Gatehouse.Person
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Config
  alias Gatehouse.Person.Runbook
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

  setup %{tmp_dir: dir} do
    remote = Path.join(dir, "remote.git")
    repo = Path.join(dir, "repo")
    bin = Path.join(dir, "bin")
    git(~w(init -q --bare --initial-branch=main #{remote}), dir)
    git(~w(init -q --initial-branch=main #{repo}), dir)
    File.write!(Path.join(repo, "a.txt"), "a\n")
    git(~w(add a.txt), repo)
    git(~w(commit -q -m base), repo)
    git(["remote", "add", "origin", remote], repo)

    # `mix prepush` of the runbook: a stub that records it ran.
    File.mkdir_p!(bin)

    File.write!(
      Path.join(bin, "mix"),
      "#!/bin/sh\necho \"$*\" >> '#{Path.join(dir, "mix.calls")}'\n"
    )

    File.chmod!(Path.join(bin, "mix"), 0o755)

    Config.put_scoped(
      :env,
      Map.new([
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"GATEHOUSE_ACTOR", nil} | @git_env
      ])
    )

    %{repo: repo, remote: remote}
  end

  defp book(dir, lines) do
    path = Path.join(dir, "steps.runbook")
    File.write!(path, Enum.join(lines, "\n") <> "\n")
    path
  end

  # The task's output lines and its exit status.
  defp person(path) do
    me = self()

    out =
      capture_io(fn ->
        status =
          try do
            Person.run([path])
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

  describe "coding-loop/FR-472/S1" do
    @describetag scenario: "coding-loop/FR-472/S1"

    test "a refused check stops the push", %{tmp_dir: dir, repo: repo, remote: remote} do
      path = book(dir, ["in #{repo}", ~s(check sh -c "exit 2"), "push origin main"])

      {out, 1} = person(path)

      assert git(~w(ls-remote #{remote}), dir) == ""
      assert out =~ ~r/stopped at step 1 \(check, exit 2\)/, out
      log = File.read!(path <> ".log")
      assert log =~ ~r/^step 1 check exit 2 /m, log
      refute log =~ "step 2", log
    end
  end

  describe "coding-loop/FR-472/S2" do
    @describetag scenario: "coding-loop/FR-472/S2"

    test "every step passes", %{tmp_dir: dir, repo: repo} do
      git(~w(checkout -q -b side), repo)
      File.write!(Path.join(repo, "side.txt"), "side\n")
      git(~w(add side.txt), repo)
      git(~w(commit -q -m side), repo)
      git(~w(checkout -q main), repo)
      File.write!(Path.join(repo, "b.txt"), "b\n")
      git(~w(add b.txt), repo)

      path =
        book(dir, [
          "in #{repo}",
          "check git diff --cached --quiet --exit-code -- a.txt",
          ~s(commit "Add b" --trailer "Approved-By: person"),
          "merge side",
          "prepush"
        ])

      {out, 0} = person(path)

      assert out =~ "ok 4/4", out
      log = File.read!(path <> ".log")

      for {kind, n} <- Enum.with_index(~w(check commit merge prepush), 1),
          do: assert(log =~ ~r/^step #{n} #{kind} exit 0 /m, log)

      assert File.exists?(Path.join(repo, "side.txt"))
      assert File.read!(Path.join(dir, "mix.calls")) == "prepush\n"
    end
  end

  describe "coding-loop/FR-472/S3" do
    @describetag scenario: "coding-loop/FR-472/S3"

    test "a commit keeps its trailers in one paragraph", %{tmp_dir: dir, repo: repo} do
      File.write!(Path.join(repo, "c.txt"), "c\n")

      path =
        book(dir, [
          "in #{repo}",
          ~s(commit "Add c" --body "Why c is here." --trailer "Approved-By: person" --trailer "Change: demo" --path c.txt)
        ])

      git(~w(add c.txt), repo)
      {_, 0} = person(path)

      message = git(~w(log -1 --format=%B), repo)

      {trailers, 0} = parse_trailers(message, repo)

      assert trailers == "Approved-By: person\nChange: demo\n"
      assert message =~ "Add c\n\nWhy c is here.\n\nApproved-By: person"
    end

    test "an agent may not push or commit an approval, and nothing runs", %{
      tmp_dir: dir,
      remote: remote
    } do
      for line <- ["push origin main", ~s(commit "x" --trailer "Approved-By: person")] do
        path = book(dir, [line])
        assert {:error, reason} = Runbook.run(path, fn _ -> :ok end, actor: :agent)
        assert reason =~ "step 1", reason
        refute File.exists?(path <> ".log")
      end

      assert git(~w(ls-remote #{remote}), dir) == ""
    end
  end

  defp parse_trailers(message, repo) do
    file = Path.join(repo, ".git/MSG")
    File.write!(file, message)
    System.cmd("git", ["interpret-trailers", "--parse", file], cd: repo, env: @git_env)
  end
end
