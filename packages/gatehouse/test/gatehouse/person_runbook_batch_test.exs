defmodule Gatehouse.PersonRunbookBatchTest do
  # protects: coding-loop/FR-2163, a runbook approves, instructs, rehearses on a clone and runs again
  # guards: Gatehouse.Person.Runbook, Mix.Tasks.Gatehouse.Person
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Config
  alias Gatehouse.Person.Runbook

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @git_env [
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"},
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@t"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@t"}
  ]

  @instruct ~s(instruct --covers test/old_test.exs --words "remove the old test")

  setup %{tmp_dir: dir} do
    repo = Path.join(dir, "repo")
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    # `approve` is the other package's task, so the stub does what it does to the tree;
    # `gatehouse.instruct` is the real one.
    put(bin, "mix", """
    #!/bin/sh
    task=$1; shift
    case $task in
      gatehouse.openspec.approve)
        dirs=
        for id in "$@"; do
          [ $id = --commit ] && continue
          at=openspec/changes/$id; dirs="$dirs $at"
          grep -q '^status: draft' $at/.openspec.yaml || { echo "$id is no draft"; exit 1; }
          echo 'status: approved' > $at/.openspec.yaml
          mv $at/proposed.yaml $at/contract.yaml
        done
        git add -A $dirs && git commit -q -m "Approve$dirs" -- $dirs ;;
      gatehouse.instruct)
        export FIXTURE_ROOT="$PWD" MIX_ENV=test; cd '#{File.cwd!()}'
        exec '#{System.find_executable("mix")}' run --no-start --no-compile --no-deps-check -e \\
          'File.cd!(System.fetch_env!("FIXTURE_ROOT")); Mix.Task.run("gatehouse.instruct", System.argv())' -- "$@" ;;
    esac
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)

    Config.put_scoped(
      :env,
      Map.new([
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"GATEHOUSE_ACTOR", nil},
        {"MIX_DEPS_PATH", nil} | @git_env
      ])
    )

    put(
      repo,
      ".gatehouse.exs",
      ~s([persons: ["t@t"]])
    )

    put(repo, "a.txt", "a\n")
    put(repo, "test/old_test.exs", "old\n")

    for id <- ~w(one two) do
      put(repo, "openspec/changes/#{id}/.openspec.yaml", "status: draft\n")
      put(repo, "openspec/changes/#{id}/proposed.yaml", "scenarios: []\n")
    end

    git(~w(init -q --initial-branch=main .), repo)
    git(~w(config user.name t), repo)
    git(~w(config user.email t@t), repo)
    git(~w(add -A), repo)
    git(~w(commit -q -m base), repo)
    git(~w(checkout -q -b side), repo)
    put(repo, "side.txt", "side\n")
    git(~w(add side.txt), repo)
    git(~w(commit -q -m side), repo)
    git(~w(checkout -q main), repo)
    %{repo: repo}
  end

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp project(name, deps) do
    app = name |> String.downcase() |> String.to_atom()

    """
    defmodule #{name}.MixProject do
      use Mix.Project
      def project, do: [app: #{inspect(app)}, version: "0.1.0", deps: #{deps}]
    end
    """
  end

  defp git(args, cd) do
    {out, 0} = System.cmd("git", args, cd: cd, stderr_to_stdout: true, env: @git_env)
    String.trim(out)
  end

  defp state(repo) do
    for args <- [~w(status --porcelain -uall), ~w(for-each-ref), ~w(diff), ~w(diff --cached)],
        do: git(args, repo)
  end

  defp book(dir, repo, lines) do
    path = Path.join(dir, "steps.runbook")
    File.write!(path, Enum.join(["in #{repo}" | lines], "\n") <> "\n")
    path
  end

  # The run's result, its step lines and the steps' own output.
  defp run(path, opts \\ []) do
    me = self()

    output =
      capture_io(fn -> send(me, {:result, Runbook.run(path, &send(me, {:line, &1}), opts)}) end)

    assert_received {:result, result}
    {result, Enum.join(lines(), "\n"), output}
  end

  defp lines do
    receive do
      {:line, line} -> [line | lines()]
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-2163/S1"
  test "an approval of two, an instruction and a merge land in that order", ctx do
    %{tmp_dir: dir, repo: repo} = ctx
    git(~w(rm -q test/old_test.exs), repo)
    path = book(dir, repo, ["approve one two", @instruct, "merge side"])

    {result, lines, output} = run(path)

    assert {result, output} == {{:ok, 3}, output}

    for {kind, n} <- [{"approve", 1}, {"instruct", 2}, {"merge", 3}],
        do: assert(lines =~ "step #{n} #{kind} exit 0 ")

    refute File.exists?(Path.join(repo, "test/old_test.exs"))

    assert [merge, instruction, approval, "base"] =
             String.split(git(~w(log --first-parent --format=%s), repo), "\n")

    assert merge =~ "Merge branch 'side'"
    assert instruction =~ "remove the old test"
    assert approval == "Approve openspec/changes/one openspec/changes/two"
  end

  @tag scenario: "coding-loop/FR-2163/S2"
  test "a rehearsal names the red step and leaves the directory", ctx do
    %{tmp_dir: dir, repo: repo} = ctx
    put(repo, "openspec/changes/two/.openspec.yaml", "status: proposed\n")
    put(repo, "notes.md", "untracked\n")
    put(repo, "a.txt", "staged\n")
    git(~w(add a.txt), repo)
    put(repo, "a.txt", "changed again\n")
    before = state(repo)

    path =
      book(dir, repo, ["approve one", "check test -f notes.md", "approve two", "push origin main"])

    {result, lines, output} = run(path, dry_run: true)

    assert {:stopped, 3, 2, "approve", 1} = result
    assert lines =~ "stopped at step 3 (approve, exit 1), 2/4 passed"
    assert output =~ "two is no draft"
    assert state(repo) == before
    refute File.exists?(path <> ".log")
  end

  @tag scenario: "coding-loop/FR-2163/S2"
  test "a rehearsal resolves a dependency's own path dependency as the directory does", ctx do
    %{tmp_dir: dir, repo: repo} = ctx
    lib = ~s|System.get_env("MIX_DEPS_PATH", "deps") <> "/lib|
    put(repo, "mix.exs", project("App", ~s([{:x, path: #{lib}/x"}, {:y, path: #{lib}/y"}])))
    put(repo, "deps/lib/x/mix.exs", project("X", "[]"))
    put(repo, "deps/lib/y/mix.exs", project("Y", ~s([{:x, path: "../x"}])))
    put(repo, ".gitignore", "/deps\n/_build\n")
    mix = System.find_executable("mix")
    path = book(dir, repo, ["check #{mix} deps"])

    assert {{:ok, 1}, _lines, output} = run(path, dry_run: true)
    assert output =~ "* x "
    refute output =~ "overriding a child dependency"
  end

  @tag scenario: "coding-loop/FR-2163/S2"
  test "a rehearsal of a push pushes nothing, and the command takes --dry-run", ctx do
    %{tmp_dir: dir, repo: repo} = ctx
    git(["remote", "add", "origin", repo], repo)
    path = book(dir, repo, ["approve one", "push origin HEAD:refs/heads/pushed"])
    before = state(repo)

    capture_io(fn -> Mix.Tasks.Gatehouse.Person.run([path, "--dry-run"]) end)

    assert_received {:mix_shell, :info, ["step 2 push not run: a dry run pushes nothing"]}
    assert state(repo) == before
  end

  @tag scenario: "coding-loop/FR-2163/S3"
  test "a second run skips what the tree holds and makes no commit twice", ctx do
    %{tmp_dir: dir, repo: repo} = ctx
    git(~w(rm -q test/old_test.exs), repo)

    path =
      book(dir, repo, [
        "approve one",
        @instruct,
        "approve two",
        "merge side",
        ~s(commit "Nothing")
      ])

    put(repo, "openspec/changes/two/.openspec.yaml", "status: proposed\n")

    assert {{:stopped, 3, 2, "approve", 1}, _, _} = run(path)
    head = git(~w(rev-parse HEAD), repo)

    put(repo, "openspec/changes/two/.openspec.yaml", "status: draft\n")
    {result, lines, output} = run(path)

    assert {result, output} == {{:ok, 5}, output}
    assert lines =~ "step 1 approve skipped\nstep 2 instruct skipped\nstep 3 approve exit 0 "
    assert lines =~ "step 5 commit skipped"
    assert git(["rev-list", "--first-parent", "--count", "#{head}..HEAD"], repo) == "2"

    assert {{:ok, 5}, again, _} = run(path)
    assert length(String.split(again, "skipped")) == 6
  end

  @tag scenario: "coding-loop/FR-2163/S3"
  test "a second run approves only the changes the first left", ctx do
    %{tmp_dir: dir, repo: repo} = ctx
    assert {{:ok, 1}, _, _} = run(book(dir, repo, ["approve one"]))
    assert {{:ok, 1}, lines, _} = run(book(dir, repo, ["approve one two"]))
    assert lines =~ "step 1 approve exit 0 "
    assert git(~w(log -1 --format=%s), repo) == "Approve openspec/changes/two"
  end

  @tag scenario: "coding-loop/FR-2163/S4"
  test "an agent or a runner is refused before the first step", ctx do
    %{tmp_dir: dir, repo: repo} = ctx

    for actor <- [:agent, :runner],
        step <- ["approve one", @instruct],
        dry_run <- [false, true] do
      path = book(dir, repo, ["check touch ran.txt", step])
      assert {{:error, reason}, "", ""} = run(path, actor: actor, dry_run: dry_run)
      assert reason =~ "step 2: "
      assert reason =~ "a person's, not the #{actor}'s"
      refute File.exists?(Path.join(repo, "ran.txt"))
    end
  end
end
