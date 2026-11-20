defmodule Gatehouse.OpenSpec.IdReservationTest do
  # protects: id_next gives each worktree of one clone its own requirement ids, under a lock, until the id is declared or the branch is gone (verification/FR-1105)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A clone whose `verification` spec runs to FR-010, committed on `main`.
  defp fixture!(root) do
    repo = Path.join(root, "repo")
    config(repo, [])

    put(
      repo,
      "openspec/specs/verification/spec.md",
      Enum.map_join(1..10, "\n", fn n ->
        "### Requirement: `verification/FR-#{String.pad_leading("#{n}", 3, "0")}` Thing #{n}\n"
      end)
    )

    put(repo, "openspec/changes/README.md", "changes\n")
    git_init(repo)
    commit(repo, "fixture")
    repo
  end

  defp worktree!(repo, branch) do
    path = Path.join([repo, "..", "wt", branch]) |> Path.expand()
    git(repo, ["worktree", "add", "-q", "-b", branch, path])
    path
  end

  # One `mix gatehouse.openspec.id_next` in its own VM, run from `dir`,
  # as a lane runs it. The VM prints `ready` and waits for a line on its
  # stdin before it runs the task, so callers can start together.
  @caller """
  [dir | argv] = System.argv()
  IO.puts("ready")
  IO.read(:stdio, :line)
  Mix.start()
  File.cd!(dir)
  Mix.Tasks.Gatehouse.Openspec.IdNext.run(argv)
  """

  defp start_caller(dir, argv) do
    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: ["-e", @caller, dir | argv],
        env: [
          {~c"ERL_LIBS", String.to_charlist(Path.join(Mix.Project.build_path(), "lib"))},
          {~c"GATEHOUSE_BASE", false}
        ]
      ])

    assert_receive {^port, {:data, "ready\n"}}, 60_000
    port
  end

  defp finish(port, out \\ "") do
    receive do
      {^port, {:data, data}} -> finish(port, out <> data)
      {^port, {:exit_status, status}} -> {out, status}
    after
      60_000 -> flunk("id_next did not finish:\n" <> out)
    end
  end

  defp id_next_cmd(dir, argv) do
    port = start_caller(dir, argv)
    Port.command(port, "go\n")
    {out, status} = finish(port)
    assert status == 0, out
    out
  end

  defp id_next(dir, argv \\ []) do
    [id | _] = dir |> id_next_cmd(["verification" | argv]) |> String.split("\n", trim: true)
    id
  end

  defp reservations(repo) do
    case File.read(Path.join(repo, ".git/gatehouse/ids.tsv")) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            [id, branch | _] <- [String.split(line, "\t")],
            do: {id, branch}

      {:error, :enoent} ->
        []
    end
  end

  @tag subject: "verification/FR-1105/S1"
  test "two worktrees in turn get distinct ids", %{tmp_dir: root} do
    repo = fixture!(root)
    a = worktree!(repo, "a")
    b = worktree!(repo, "b")

    assert id_next(a) == "verification/FR-011"
    assert id_next(b) == "verification/FR-012"
    assert id_next(a) == "verification/FR-013"

    assert reservations(repo) == [
             {"verification/FR-011", "a"},
             {"verification/FR-012", "b"},
             {"verification/FR-013", "a"}
           ]
  end

  # With another lane's id between them, the maximum alone would hide a
  # lane that skips its own rows; two calls in a row do not.
  @tag subject: "verification/FR-1105/S1"
  test "a lane asking twice in a row gets two ids", %{tmp_dir: root} do
    repo = fixture!(root)
    a = worktree!(repo, "a")

    assert id_next(a) == "verification/FR-011"
    assert id_next(a) == "verification/FR-012"
  end

  @tag subject: "verification/FR-1105/S2"
  test "a reservation ends with its branch, and its id goes to the next lane",
       %{tmp_dir: root} do
    repo = fixture!(root)
    a = worktree!(repo, "a")
    b = worktree!(repo, "b")

    assert id_next(a) == "verification/FR-011"
    assert id_next(b) == "verification/FR-012"

    git(repo, ["worktree", "remove", "--force", b])
    git(repo, ~w(branch -D b))
    c = worktree!(repo, "c")

    assert id_next(c) == "verification/FR-012"
    assert reservations(repo) == [{"verification/FR-011", "a"}, {"verification/FR-012", "c"}]
  end

  @tag subject: "verification/FR-1105/S2"
  test "a reservation ends once the base declares its id", %{tmp_dir: root} do
    repo = fixture!(root)
    a = worktree!(repo, "a")

    assert id_next(a) == "verification/FR-011"

    put(
      repo,
      "openspec/specs/verification/spec.md",
      File.read!(Path.join(repo, "openspec/specs/verification/spec.md")) <>
        "\n### Requirement: `verification/FR-011` Landed\n"
    )

    commit(repo, "land FR-011")
    b = worktree!(repo, "b")

    assert id_next(b) == "verification/FR-012"
    assert reservations(repo) == [{"verification/FR-012", "b"}]
  end

  @tag subject: "verification/FR-1105/S3"
  test "eight worktrees asking at once get eight distinct ids", %{tmp_dir: root} do
    repo = fixture!(root)
    worktrees = for n <- 1..8, do: worktree!(repo, "lane-#{n}")
    callers = for wt <- worktrees, do: start_caller(wt, ["verification"])
    Enum.each(callers, &Port.command(&1, "go\n"))

    ids =
      for port <- callers do
        {out, status} = finish(port)
        assert status == 0, out
        out |> String.split("\n", trim: true) |> hd()
      end

    assert ids |> Enum.uniq() |> length() == 8

    assert Enum.sort(ids) ==
             for(n <- 11..18, do: "verification/FR-" <> String.pad_leading("#{n}", 3, "0"))

    assert length(reservations(repo)) == 8
  end

  @tag subject: "verification/FR-1105/S4"
  test "a peek prints the next id and reserves nothing", %{tmp_dir: root} do
    repo = fixture!(root)
    a = worktree!(repo, "a")
    b = worktree!(repo, "b")

    peek = id_next_cmd(a, ["verification", "--peek"])
    assert peek =~ ~r/\Averification\/FR-011\n/
    assert peek =~ "not reserved"

    assert id_next(b) == "verification/FR-011"
    assert reservations(repo) == [{"verification/FR-011", "b"}]
  end
end
