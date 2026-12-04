# protects: coding-loop/FR-417 the watch reads its view's Mix tasks once per commit, a lane worktree on every pick
defmodule Lagrange.Loop.WatchDefinedCacheTest do
  # Not async: the counting `git` goes first on the process-wide PATH.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Store.TaskRun
  alias Lagrange.Loop.Tasks

  defp parked!(root, task) do
    loop = parked_loop!(root, "c")

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: task, branch: "loop/c/x"},
        action: :start
      )

    Ash.update!(run, %{ask: "blocked: task #{task}: needs a person"}, action: :park)
  end

  defp counting_git!(dir) do
    real = System.find_executable("git")
    bin = Path.join(dir, "bin")
    log = Path.join(dir, "git.log")
    File.mkdir_p!(bin)

    File.write!(
      Path.join(bin, "git"),
      "#!/bin/sh\necho \"$*\" >> '#{log}'\nexec '#{real}' \"$@\"\n"
    )

    File.chmod!(Path.join(bin, "git"), 0o755)
    path = System.get_env("PATH")
    System.put_env("PATH", bin <> ":" <> path)
    on_exit(fn -> System.put_env("PATH", path) end)
    log
  end

  # The `git grep` calls logged since the last count.
  defp greps(log) do
    lines = if File.exists?(log), do: String.split(File.read!(log), "\n", trim: true), else: []
    File.rm(log)
    Enum.count(lines, &(subcommand(String.split(&1, " ")) == "grep"))
  end

  defp subcommand([flag, _ | rest]) when flag in ["-C", "-c"], do: subcommand(rest)
  defp subcommand(["--" <> _ | rest]), do: subcommand(rest)
  defp subcommand([name | _]), do: name
  defp subcommand([]), do: nil

  defp five_waiting!(dir) do
    ids = for i <- 1..5, do: "1.#{i}"
    root = repo!(dir, %{"c" => %{tasks: tasks(Enum.map(ids, &"#{&1} Build it {tokens: 1000}"))}})
    Enum.each(ids, &parked!(root, &1))
    root
  end

  @tag scenario: "coding-loop/FR-417/S1"
  test "coding-loop/FR-417/S1 five waiting runs, one reading", %{dir: dir} do
    root = five_waiting!(dir)
    log = counting_git!(dir)

    tick(root)

    assert greps(log) == 2
  end

  @tag scenario: "coding-loop/FR-417/S2"
  test "coding-loop/FR-417/S2 an unmoved base reads nothing", %{dir: dir} do
    root = five_waiting!(dir)
    log = counting_git!(dir)
    tick(root)
    assert greps(log) == 2

    tick(root)

    assert greps(log) == 0
  end

  @tag scenario: "coding-loop/FR-417/S3"
  test "coding-loop/FR-417/S3 a new commit is read again", %{dir: dir} do
    task = "lib/mix/tasks/fixture.check.ex"

    root =
      repo!(
        dir,
        %{"c" => %{tasks: tasks(["1.1 Check it. Verify `mix fixture.check` passes."])}},
        files: %{task => "defmodule Mix.Tasks.Fixture.Check do\nend\n"}
      )

    run = parked!(root, "1.1")
    tick(root)
    assert Ash.get!(TaskRun, run.id).state == :waiting

    File.rm!(Path.join(root, task))
    git!(root, ["commit", "-q", "-am", "drop fixture.check"])
    tick(root)

    assert %{state: :failed, ask: "withdrawn: " <> reason} = Ash.get!(TaskRun, run.id)
    assert reason =~ "fixture.check"
  end

  @tag scenario: "coding-loop/FR-417/S4"
  test "coding-loop/FR-417/S4 a lane worktree is read each time", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Make it. Verify `mix fixture.new` passes."])}})

    assert {[], [{%{id: "1.1"}, reason}]} = Tasks.pick(root, "c")
    assert reason =~ "fixture.new"

    write!(root, "lib/mix/tasks/fixture.new.ex", "defmodule Mix.Tasks.Fixture.New do\nend\n")

    assert {[%{id: "1.1"}], []} = Tasks.pick(root, "c")
  end
end
