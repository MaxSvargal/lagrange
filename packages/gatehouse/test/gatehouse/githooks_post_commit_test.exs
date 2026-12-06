# protects: coding-loop/FR-612 - the shipped post-commit hook starts the
# product's claim command for a commit that works on a change, detached, and
# starts nothing for any other commit, a loop run, or a product with no
# claim command.
defmodule Gatehouse.GithooksPostCommitTest do
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture, only: [git!: 2, put!: 3]

  alias Gatehouse.Githooks.PostCommit

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @author ["-c", "user.name=t", "-c", "user.email=t@t"]

  defp fixture(root, claim \\ :fixture) do
    project = Path.join(root, "project")
    File.mkdir_p!(project)
    git!(project, ["init", "-q", "-b", "main"])
    calls = Path.join(root, "claim-calls")
    command = Path.join(root, "claim")
    File.write!(command, "#!/bin/sh\necho \"$*\" >> '#{calls}'\n")
    File.chmod!(command, 0o755)

    config =
      case claim do
        :fixture -> "[githooks: [claim: #{inspect(command)}]]\n"
        :none -> "[]\n"
      end

    put!(project, ".gatehouse.exs", config)
    put!(project, "mix.exs", "# fixture\n")
    put!(project, "openspec/changes/c-one/tasks.md", "- [ ] 1.1 Work\n")
    git!(project, ["add", "-A"])
    git!(project, @author ++ ["commit", "-q", "--no-verify", "-m", "Base"])
    %{project: project, calls: calls, command: command, root: root}
  end

  defp fifo!(root, name) do
    path = Path.join(root, name)
    {_, 0} = System.cmd("mkfifo", [path])
    path
  end

  defp reader(path), do: Task.async(fn -> elem(System.cmd("cat", [path]), 0) end)
  defp from_fifo(task), do: task |> Task.await(15_000) |> String.trim()

  defp commit!(%{project: project}, files, message \\ "Work") do
    for {path, text} <- files, do: put!(project, path, text)
    git!(project, ["add", "-A"])
    git!(project, @author ++ ["commit", "-q", "--no-verify", "-m", message])
  end

  defp run(fx, opts \\ []) do
    PostCommit.run(fx.project, Keyword.merge([host: "laptop", env: %{}, detach: false], opts))
  end

  defp calls(%{calls: calls}) do
    case File.read(calls) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  defp log(%{project: project}) do
    case File.read(Path.join([project, ".git", "gatehouse", "claim.log"])) do
      {:ok, text} -> text
      {:error, :enoent} -> ""
    end
  end

  @tag subject: "coding-loop/FR-612/S1"
  test "a commit that ticks a task claims the change on main@host and returns at once",
       %{tmp_dir: root} do
    fx = fixture(root)
    fifo = fifo!(root, "claimed")
    reader = reader(fifo)
    File.write!(fx.command, "#!/bin/sh\nsleep 1\necho \"$*\" > '#{fifo}'\n")
    commit!(fx, [{"openspec/changes/c-one/tasks.md", "- [x] 1.1 Work\n"}])

    {micros, :ok} = :timer.tc(fn -> run(fx, detach: true) end)
    assert micros < 1_000_000

    assert from_fifo(reader) == "--branch main@laptop c-one"
    assert log(fx) =~ "#{fx.command} --branch main@laptop c-one started"
  end

  @tag subject: "coding-loop/FR-612/S1"
  test "a Change trailer claims the change for the branch", %{tmp_dir: root} do
    fx = fixture(root)
    git!(fx.project, ["checkout", "-q", "-b", "lane/x"])
    commit!(fx, [{"lib.txt", "a\n"}], "Work\n\nChange: c-one\nTask: 1.1")

    assert :ok = run(fx)
    assert calls(fx) == ["--branch lane/x c-one"]
  end

  @tag subject: "coding-loop/FR-612/S2"
  test "commits the hook leaves alone", %{tmp_dir: root} do
    fx = fixture(root)
    commit!(fx, [{"lib.txt", "a\n"}])
    assert :ok = run(fx)
    assert calls(fx) == []

    commit!(fx, [{"openspec/changes/c-one/tasks.md", "- [x] 1.1 Work\n"}], "Tick")
    assert :ok = run(fx, env: %{"LAGRANGE_LOOP_RUN" => "r1"})
    assert calls(fx) == []

    git!(fx.project, ["checkout", "-q", "--detach"])
    commit!(fx, [{"openspec/changes/c-one/tasks.md", "- [ ] 1.1 Work\n"}], "Untick")
    assert :ok = run(fx)
    assert calls(fx) == []
    assert log(fx) == ""
  end

  @tag subject: "coding-loop/FR-612/S2"
  test "a draft or an approval that ticks no task claims nothing", %{tmp_dir: root} do
    fx = fixture(root)
    git!(fx.project, ["checkout", "-q", "-b", "draft/x"])
    commit!(fx, [{"openspec/changes/c-two/tasks.md", "- [ ] 1.1 Work\n- [ ] 1.2 More\n"}])
    assert :ok = run(fx)

    commit!(fx, [{"openspec/changes/c-two/tasks.md", "- [ ] 1.1 Work\n  Verify: S1\n"}])
    assert :ok = run(fx)
    assert calls(fx) == []
  end

  @tag subject: "coding-loop/FR-612/S2"
  test "a product with no claim command and an archived change start nothing",
       %{tmp_dir: root} do
    fx = fixture(root, :none)
    commit!(fx, [{"openspec/changes/c-one/tasks.md", "- [x] 1.1 Work\n"}])
    assert :ok = run(fx)
    assert calls(fx) == []

    fx2 = fixture(Path.join(root, "two"))
    commit!(fx2, [{"openspec/changes/archive/2026-01-01-c-one/tasks.md", "- [x] 1.1\n"}])
    assert :ok = run(fx2)
    assert calls(fx2) == []
  end

  @tag subject: "coding-loop/FR-612/S2"
  test "a commit already on a mirror's main claims nothing", %{tmp_dir: root} do
    fx = fixture(root)
    commit!(fx, [{"openspec/changes/c-one/tasks.md", "- [x] 1.1 Work\n"}])
    head = git!(fx.project, ["rev-parse", "HEAD"]) |> String.trim()
    git!(fx.project, ["update-ref", "refs/remotes/server/main", head])

    assert :ok = run(fx)
    assert calls(fx) == []
  end

  defp fake_mix(root, body) do
    bin = Path.join(root, "bin")
    put!(bin, "mix", "#!/bin/sh\n#{body}\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)
    bin
  end

  defp hook(fx, bin, env) do
    hook = Path.join(Gatehouse.Githooks.dir(), "post-commit")
    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"LAGRANGE_LOOP_RUN", nil} | env]
    System.cmd("sh", [hook], cd: fx.project, env: env, stderr_to_stdout: true)
  end

  @tag subject: "coding-loop/FR-612/S1"
  test "the shipped hook returns within a second while the mix command runs on",
       %{tmp_dir: root} do
    fx = fixture(root)
    fifo = fifo!(root, "mix-calls")
    reader = reader(fifo)
    bin = fake_mix(root, "sleep 2\necho \"$*\" > '#{fifo}'")

    {micros, {_, 0}} = :timer.tc(fn -> hook(fx, bin, []) end)
    assert micros < 1_000_000

    assert from_fifo(reader) == "gatehouse.githooks.hook post-commit"
  end

  @tag subject: "coding-loop/FR-612/S2"
  test "the shipped hook starts no mix in a loop run", %{tmp_dir: root} do
    fx = fixture(root)
    fifo = fifo!(root, "mix-calls")
    reader = reader(fifo)

    bin =
      fake_mix(
        root,
        "if [ -z \"$LAGRANGE_LOOP_RUN\" ]; then sleep 1; fi\necho \"run=${LAGRANGE_LOOP_RUN:-none}\" > '#{fifo}'"
      )

    assert {_, 0} = hook(fx, bin, [{"LAGRANGE_LOOP_RUN", "r1"}])
    assert {_, 0} = hook(fx, bin, [])

    assert from_fifo(reader) == "run=none"
  end
end
