defmodule Ops.LandBatchTest do
  @moduledoc """
  `coding-loop/FR-359`: `mix lagrange.land BRANCH... --batch NAME` plans,
  merges in a throwaway tree, rehearses in one turn, queues the prepush and
  waits on it by id, imports the pass and, with `--push`, moves `main` and
  `green` by compare-and-swap; a red batch bisects.
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  # protects: coding-loop/FR-359

  alias Gatehouse.Gates
  alias Ops.Land.{Batch, Queue}

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    stub = Path.join(dir, "bin/mix")
    File.mkdir_p!(Path.dirname(stub))

    File.write!(stub, """
    #!/usr/bin/env bash
    printf '%s\\n' "$*" >> "#{dir}/mix.log"
    if [ "$1" = lagrange.loop ] && [ "$2" = rehearse ]; then
      shift 2
      for name in "$@"; do
        if [ -n "${STUB_SAME:-}" ]; then text="tree: stale"; else text="tree: fresh"; fi
        echo "$text" > "openspec/changes/$name/rehearsal.txt"
      done
    fi
    if [ "$1" = gatehouse.heavy ] && [ "$2" = enqueue ]; then echo "compiling"; echo "run-7"; fi
    if [ "$1" = gatehouse.heavy ] && [ "$2" = wait ]; then echo "prepush is red"; exit "${STUB_WAIT:-0}"; fi
    exit 0
    """)

    File.chmod!(stub, 0o755)

    origin = Path.join(dir, "origin.git")
    root = Path.join(dir, "repo")
    git(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git(dir, ["clone", "-q", origin, root])
    put(root, ".gatehouse.exs", "[]\n")
    put(root, ".gitignore", "deps/\n_build/\n")
    put(root, "tracked.txt", "clean\n")
    commit(root, "init")
    git(root, ["push", "-q", "origin", "main", "main:green"])

    for name <- ~w(b c d), do: lane(root, "lane/" <> name, %{"#{name}.txt" => name})

    lane(root, "lane/a", %{
      "a.txt" => "a",
      "packages/lagrange_loop/lib/a.ex" => "a",
      "openspec/changes/x/rehearsal.txt" => "tree: stale\n",
      "openspec/changes/y/rehearsal.txt" => "tree: stale\n"
    })

    lane(root, "lane/bad", %{"bad.txt" => "bad"})

    File.write!(Path.join(root, "tracked.txt"), "dirty\n")
    {:ok, agent} = Agent.start_link(fn -> [] end)

    {:ok,
     root: root,
     origin: origin,
     agent: agent,
     log: Path.join(dir, "mix.log"),
     opts: [mix: stub, env: identity(), dir: Path.join(dir, "land-tree")]}
  end

  defp queue(ctx, on_wait \\ fn _n, _dir -> :ok end) do
    enqueue = fn _dir, command, _env ->
      Agent.update(ctx.agent, &[{:enqueue, command} | &1])
      {:ok, "run-#{length(Agent.get(ctx.agent, & &1))}"}
    end

    wait = fn dir, id, _env ->
      n = Agent.get_and_update(ctx.agent, fn calls -> {length(calls), [{:wait, id} | calls]} end)
      on_wait.(n, dir)

      if File.exists?(Path.join(dir, "bad.txt")) do
        {:ok, 1, "failed steps: test (bad.txt)"}
      else
        head = String.trim(git(dir, ["rev-parse", "HEAD"]))
        tree = String.trim(git(dir, ["rev-parse", "HEAD^{tree}"]))
        File.mkdir_p!(Path.join(dir, "_build"))

        File.write!(Path.join(dir, "_build/prepush.passed"), "prepush\t#{head}\t#{tree}\n", [
          :append
        ])

        {:ok, 0, "green"}
      end
    end

    [enqueue: enqueue, wait: wait]
  end

  defp land(ctx, branches, opts) do
    with_io(fn -> Batch.run(ctx.root, branches, opts ++ ctx.opts) end)
  end

  defp checkout(ctx) do
    for args <- [~w(rev-parse HEAD), ~w(branch --show-current), ~w(status --porcelain)],
        do: git(ctx.root, args)
  end

  defp waits(ctx), do: for({:wait, id} <- Agent.get(ctx.agent, & &1), do: id)

  @tag scenario: "coding-loop/FR-359/S1"
  test "a green batch rehearses in one turn, imports its pass and lands", ctx do
    before = checkout(ctx)

    assert {{:ok, outcome}, _} =
             land(ctx, ["lane/a", "lane/c"], [batch: "b1", push: true] ++ queue(ctx))

    assert outcome.landed == ["lane/a", "lane/c"]
    assert outcome.pushed
    assert rev(ctx.origin, "main") == outcome.head
    assert rev(ctx.origin, "green") == outcome.head
    assert Gates.passed?(:prepush, outcome.head, ctx.root)

    rehearsals = ctx.log |> File.read!() |> String.split("\n") |> Enum.filter(&(&1 =~ "rehearse"))
    assert rehearsals == ["lagrange.loop rehearse x y"]

    assert git(ctx.origin, ["show", "#{outcome.head}:openspec/changes/y/rehearsal.txt"]) ==
             "tree: fresh\n"

    assert [{:enqueue, ["mix", "prepush", "--since", "origin/green"]}] =
             for({:enqueue, _} = call <- Agent.get(ctx.agent, & &1), do: call)

    assert checkout(ctx) == before
    refute File.exists?(ctx.opts[:dir])
  end

  @tag scenario: "coding-loop/FR-359/S1"
  test "a rehearsal that changes nothing is no commit and no failure", ctx do
    opts = Keyword.update!(ctx.opts, :env, &[{"STUB_SAME", "1"} | &1])

    assert {{:ok, outcome}, _} =
             with_io(fn ->
               Batch.run(ctx.root, ["lane/a"], [batch: "b1"] ++ queue(ctx) ++ opts)
             end)

    assert outcome.landed == ["lane/a"]
    refute git(ctx.root, ["log", "--format=%s", outcome.head]) =~ "Rehearse"
  end

  @tag scenario: "coding-loop/FR-359/S2"
  test "main moved during the prepush is merged and proved once more before the push", ctx do
    moved = move(ctx, "side")

    assert {{:ok, outcome}, _} =
             land(
               ctx,
               ["lane/b"],
               [batch: "b2", push: true] ++ queue(ctx, fn n, _ -> if n == 1, do: moved.() end)
             )

    assert length(waits(ctx)) == 2
    assert rev(ctx.origin, "main") == outcome.head
    side = rev(ctx.origin, "side")

    assert {_, 0} =
             System.cmd("git", ["-C", ctx.root, "merge-base", "--is-ancestor", side, outcome.head])
  end

  @tag scenario: "coding-loop/FR-359/S2"
  test "a second move stops the landing naming both heads and pushes nothing", ctx do
    moved = move(ctx, "side")
    again = move(ctx, "side2")

    on_wait = fn
      1, _ -> moved.()
      _, _ -> again.()
    end

    assert {{:error, message}, _} =
             land(ctx, ["lane/b"], [batch: "b2", push: true] ++ queue(ctx, on_wait))

    main = rev(ctx.origin, "main")
    assert main == rev(ctx.origin, "side2")
    assert message =~ "main moved twice"
    assert message =~ main
    refute rev(ctx.origin, "green") == main
  end

  @tag scenario: "coding-loop/FR-359/S3"
  test "a red batch of four bisects and lands the three green lanes", ctx do
    lanes = ["lane/b", "lane/c", "lane/bad", "lane/d"]

    assert {{:ok, outcome}, _} = land(ctx, lanes, [batch: "b3", push: true] ++ queue(ctx))

    assert outcome.landed == ["lane/b", "lane/c", "lane/d"]
    assert [{"lane/bad", findings}] = outcome.culprits
    assert findings =~ "failed steps: test"
    main = rev(ctx.origin, "main")
    assert main == outcome.head

    files = git(ctx.origin, ["ls-tree", "--name-only", main])
    assert files =~ "b.txt" and files =~ "c.txt" and files =~ "d.txt"
    refute files =~ "bad.txt"
    assert Batch.format(outcome) =~ "red: lane/bad"
  end

  @tag scenario: "coding-loop/FR-359/S3"
  test "the verdict is the waited run's status, not the queueing step's", ctx do
    env = [
      {"PATH", Path.dirname(ctx.opts[:mix]) <> ":" <> System.get_env("PATH")},
      {"STUB_WAIT", "3"}
    ]

    assert {:ok, "run-7"} = Queue.enqueue(ctx.root, ["mix", "prepush"], env, ctx.opts[:mix])

    assert {{:ok, 3, tail}, _} =
             with_io(fn -> Queue.wait(ctx.root, "run-7", env, ctx.opts[:mix]) end)

    assert tail =~ "prepush is red"

    assert File.read!(ctx.log) =~
             "gatehouse.heavy enqueue -- mix prepush\ngatehouse.heavy wait run-7\n"

    red = [enqueue: fn _, _, _ -> {:ok, "run-1"} end, wait: fn _, _, _ -> {:ok, 3, "red"} end]
    main = rev(ctx.origin, "main")

    assert {{:ok, outcome}, _} = land(ctx, ["lane/b"], [batch: "b5", push: true] ++ red)
    assert outcome.landed == []
    assert [{"lane/b", "heavy run run-1 exited 3:\nred"}] = outcome.culprits
    assert rev(ctx.origin, "main") == main
    refute File.exists?(Gates.ledger(:prepush, ctx.root))
  end

  @tag scenario: "coding-loop/FR-359/S4"
  test "without --push it prints the one push and moves no remote ref", ctx do
    main = rev(ctx.origin, "main")

    assert {{:ok, outcome}, _} = land(ctx, ["lane/b", "lane/c"], [batch: "b4"] ++ queue(ctx))

    refute outcome.pushed
    assert rev(ctx.origin, "main") == main
    assert rev(ctx.origin, "green") == main

    assert outcome.push ==
             "git -C #{ctx.root} push --atomic --force-with-lease=refs/heads/main:#{main} " <>
               "--force-with-lease=refs/heads/green:#{main} origin " <>
               "#{outcome.head}:refs/heads/main #{outcome.head}:refs/heads/green"

    assert Batch.format(outcome) =~ "push with:\n  " <> outcome.push
  end

  defp move(ctx, branch) do
    fn ->
      g = &git(ctx.origin, &1)
      tree = String.trim(g.(["rev-parse", "refs/heads/main^{tree}"]))
      new = String.trim(g.(["commit-tree", "-p", "refs/heads/main", "-m", branch, tree]))
      g.(["update-ref", "refs/heads/main", new])
      g.(["update-ref", "refs/heads/#{branch}", new])
    end
  end

  @tag scenario: "verification/FR-1354/S2"
  test "a pushed batch records one task_landed per task it lands", ctx do
    put(ctx.root, "openspec/changes/t/.openspec.yaml", "status: approved\n")
    put(ctx.root, "openspec/changes/t/tasks.md", "## 1. Work\n\n- [ ] 1.1 One\n")
    # An approved change carries its rehearsal record, so the batch rehearses
    # nothing and its head is the lane's ticking commit (`coding-loop/FR-608`).
    put(ctx.root, "openspec/changes/t/rehearsal.txt", "tree: fresh\n")
    git(ctx.root, ["add", "openspec"])
    git(ctx.root, ["commit", "-q", "-m", "approve t"])
    git(ctx.root, ["push", "-q", "origin", "main", "main:green"])
    lane(ctx.root, "lane/t", %{"openspec/changes/t/tasks.md" => "## 1. Work\n\n- [x] 1.1 One\n"})

    assert {{:ok, outcome}, _} =
             land(ctx, ["lane/t"], [batch: "b6", push: true] ++ queue(ctx))

    assert outcome.pushed

    assert [%{"change" => "t", "task" => "1.1", "data" => %{"commit" => sha}}] =
             Gatehouse.Events.read(ctx.root, with_test: true, kind: "task_landed")

    assert sha == outcome.head
  end

  defp lane(root, branch, files) do
    git(root, ["switch", "-q", "-c", branch, "main"])
    for {rel, text} <- files, do: put(root, rel, text)
    commit(root, branch)
    git(root, ["switch", "-q", "main"])
  end

  defp rev(dir, ref), do: String.trim(git(dir, ["rev-parse", ref]))

  defp put(root, rel, text) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  defp commit(root, message) do
    git(root, ["add", "-A"])
    git(root, ["commit", "-q", "-m", message])
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", ["-C", dir | args], env: identity(), stderr_to_stdout: true)
    out
  end

  defp identity do
    [
      {"GIT_AUTHOR_NAME", "t"},
      {"GIT_AUTHOR_EMAIL", "t@example.com"},
      {"GIT_COMMITTER_NAME", "t"},
      {"GIT_COMMITTER_EMAIL", "t@example.com"},
      {"GIT_CONFIG_GLOBAL", "/dev/null"}
    ]
  end
end
