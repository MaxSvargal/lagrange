defmodule Ops.LoopRehearsalPendingTest do
  # protects: the changes a rehearsal is run for before a prepush (the landing's rehearsal step and `mix lagrange.loop rehearse --stale` in the workspace) are exactly the ones loop.rehearsal rejects: a missing record, a stale one and an archived change's missing one, never a deleted change; and the workspace routes --stale through that set; coding-loop/FR-608 every open non-draft change with no record is selected whatever the base and the diff
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @lib "packages/lagrange_loop/lib"
  @runner @lib <> "/lagrange/loop/runner.ex"

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit!(dir, message) do
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", message])
  end

  # A lane that changes the runner and names four changes: `none` holds no
  # record, `old` records another tree, `fresh` records this one, `filed` was
  # archived on the lane with no record and `gone` was deleted.
  defp lane!(dir) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @runner, "defmodule Runner, do: nil\n")

    for name <- ~w(none old fresh filed gone),
        do: put!(dir, "openspec/changes/#{name}/tasks.md", "- [ ] 1.1 Do\n")

    put!(dir, "openspec/changes/old/rehearsal.txt", "cli: 1\nmodel: m\ntree: old\n")
    commit!(dir, "base")
    git!(dir, ["checkout", "-q", "-b", "work"])

    for name <- ~w(none old fresh filed gone) do
      put!(dir, "openspec/changes/#{name}/tasks.md", "- [x] 1.1 Do\n")
      commit!(dir, "#{name} 1.1: do\n\nChange: #{name}\nTask: 1.1")
    end

    File.mkdir_p!(Path.join(dir, "openspec/changes/archive"))
    git!(dir, ["mv", "openspec/changes/filed", "openspec/changes/archive/2026-11-16-filed"])
    git!(dir, ["rm", "-q", "-r", "openspec/changes/gone"])
    put!(dir, @runner, "defmodule Runner, do: :changed\n")
    commit!(dir, "runner, archive filed, delete gone")
    tree = Ops.LoopRehearsal.tree(dir)
    put!(dir, "openspec/changes/fresh/rehearsal.txt", "cli: 1\nmodel: m\ntree: #{tree}\n")
    commit!(dir, "fresh rehearsal\n\nChange: fresh")
    dir
  end

  defp rejected(dir) do
    {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :all)

    for [_line, name] <- Regex.scan(~r/run mix lagrange.loop rehearse (\S+)/, text),
        do: name
  end

  @tag scenario: "coding-loop/FR-389/S4"
  test "pending is the set loop.rehearsal rejects: missing, stale and archived-missing records",
       %{tmp_dir: dir} do
    lane!(dir)

    assert Ops.LoopRehearsal.pending(dir, base: "main") |> Enum.sort() == ~w(filed none old)
    assert Ops.LoopRehearsal.run(dir, base: "main", scope: :all) == :ok

    git!(dir, ["rm", "-q", "openspec/changes/fresh/rehearsal.txt"])
    commit!(dir, "drop fresh record")

    assert Ops.LoopRehearsal.pending(dir, base: "main") |> Enum.sort() ==
             ~w(filed fresh none old)

    assert rejected(dir) |> Enum.sort() == ~w(filed fresh none old)
  end

  @tag scenario: "coding-loop/FR-389/S4"
  test "an archived change's record is written to and staged from its archived directory",
       %{tmp_dir: dir} do
    lane!(dir)

    assert Ops.LoopRehearsal.record(dir, "filed") ==
             "openspec/changes/archive/2026-11-16-filed/rehearsal.txt"

    assert Ops.LoopRehearsal.record(dir, "none") == "openspec/changes/none/rehearsal.txt"
  end

  # A checkout on `main` with an approved change `bare` and no record, a
  # draft `sketch` with none, and an approved change `kept` whose record
  # names this lib tree; the base is the checkout's own commit, so the diff
  # changes no accounting file.
  defp still!(dir) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @runner, "defmodule Runner, do: nil\n")

    for {name, status} <- [{"bare", "approved"}, {"sketch", "draft"}, {"kept", "approved"}] do
      put!(dir, "openspec/changes/#{name}/.openspec.yaml", "status: #{status}\n")
      put!(dir, "openspec/changes/#{name}/tasks.md", "- [ ] 1.1 Do\n")
    end

    put!(dir, "openspec/changes/kept/rehearsal.txt", "cli: 1\nmodel: m\ntree: pending\n")
    commit!(dir, "base")
    tree = Ops.LoopRehearsal.tree(dir)
    put!(dir, "openspec/changes/kept/rehearsal.txt", "cli: 1\nmodel: m\ntree: #{tree}\n")
    commit!(dir, "kept rehearsal")
    dir
  end

  @tag scenario: "coding-loop/FR-608/S1"
  test "a missing record is selected with no accounting diff, a draft and a fresh record are not",
       %{tmp_dir: dir} do
    still!(dir)

    assert Ops.LoopRehearsal.pending(dir, base: "main") == ["bare"]
  end

  @tag scenario: "coding-loop/FR-608/S2"
  test "a missing record is selected when the base names no commit", %{tmp_dir: dir} do
    still!(dir)

    assert Ops.LoopRehearsal.pending(dir, base: "nothing") == ["bare"]
  end

  test "the workspace's mix lagrange.loop rehearse --stale selects through pending/2" do
    for env <- [:dev, :test] do
      config = Config.Reader.read!(Path.expand("../../config/config.exs", __DIR__), env: env)
      assert {module, function} = config[:lagrange_loop][:rehearsal_pending]
      assert {module, function} == {Ops.LoopRehearsal, :pending}
      assert Code.ensure_loaded?(module) and function_exported?(module, function, 1)
    end
  end
end
