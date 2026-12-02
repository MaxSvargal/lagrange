defmodule Lagrange.Loop.SteerEffectOutsideTransactionTest do
  # protects: coding-loop/FR-799 a steer's effect runs outside any database
  # transaction, and one conditional update on the rev read records it.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Repo, Steer}
  alias Lagrange.Loop.Store.Subject

  @moduletag :real_schemas

  defp fixture(dir, hook) do
    root = repo!(dir, %{"a" => planned(), "b" => planned(), "c" => planned()})
    root = File.cd!(root, fn -> File.cwd!() end)
    hooks = Path.join(dir, "hooks")
    write!(hooks, "pre-commit", "#!/bin/sh\n" <> hook)
    File.chmod!(Path.join(hooks, "pre-commit"), 0o755)
    git!(root, ["config", "core.hooksPath", hooks])
    root
  end

  defp seed!(root, rev) do
    Ash.Seed.seed!(Subject, %{
      repo_root: root,
      subject: "priority",
      value: Steer.order(root),
      rev: rev,
      person: "bo",
      updated_at: DateTime.utc_now()
    })
  end

  defp own_repo(opts) do
    config =
      Repo.config()
      |> Keyword.merge(opts)
      |> Keyword.merge(name: nil, pool: DBConnection.ConnectionPool)

    {:ok, pid} = Repo.start_link(config)
    on_exit(fn -> if Process.alive?(pid), do: Supervisor.stop(pid) end)
    pid
  end

  defp tip(root), do: git!(root, ["rev-parse", "main"])

  @tag scenario: "coding-loop/FR-799/S1"
  test "an effect longer than the checkout timeout is recorded", %{dir: dir} do
    root = fixture(dir, "sleep 1\n")
    seed!(root, 4)
    before = tip(root)
    repo = own_repo(timeout: 200)
    Repo.put_dynamic_repo(repo)

    assert {:ok, :applied, %{rev: 5}} =
             Steer.priority(root, "c", 1, rev: 4, by: :orchestrator, person: "ann")

    Repo.put_dynamic_repo(Repo)
    assert git!(root, ["rev-list", "--count", "#{before}..main"]) == "1"
    assert git!(root, ["show", "main:openspec/changes/c/.openspec.yaml"]) =~ "priority: 1"
  end

  @tag scenario: "coding-loop/FR-799/S2"
  test "no connection is held while the effect runs", %{dir: dir} do
    fifo = Path.join(dir, "release")
    {_, 0} = System.cmd("mkfifo", [fifo])
    root = fixture(dir, "cat #{fifo} > /dev/null\n")
    seed!(root, 2)
    repo = own_repo(pool_size: 1)

    steer =
      Task.async(fn ->
        Repo.put_dynamic_repo(repo)
        Steer.priority(root, "c", 1, rev: 2, by: :orchestrator, person: "ann")
      end)

    read =
      Task.async(fn ->
        Process.sleep(300)
        Repo.put_dynamic_repo(repo)
        started = System.monotonic_time(:millisecond)
        row = Ash.get!(Subject, %{repo_root: root, subject: "priority"})
        {row, System.monotonic_time(:millisecond) - started}
      end)

    assert {%{rev: 2}, waited} = Task.await(read, 5_000)
    assert waited < 1_000

    File.write!(fifo, "go\n")
    assert {:ok, :applied, %{rev: 3}} = Task.await(steer, 30_000)
  end

  @tag scenario: "coding-loop/FR-799/S3"
  test "of two racing steers one is kept", %{dir: dir} do
    for round <- 1..20 do
      root = fixture(Path.join(dir, "r#{round}"), "exit 0\n")
      rev = round * 10
      seed!(root, rev)
      before = tip(root)

      results =
        [{"a", 1}, {"b", 1}]
        |> Enum.map(fn {change, n} ->
          Task.async(fn ->
            receive do
              :go -> Steer.priority(root, change, n + round, rev: rev, by: :orchestrator)
            end
          end)
        end)
        |> tap(fn tasks -> Enum.each(tasks, &send(&1.pid, :go)) end)
        |> Task.await_many(30_000)

      assert [{:ok, :applied, %{rev: won}}] = Enum.filter(results, &match?({:ok, _, _}, &1))
      assert won == rev + 1
      assert [{:error, refusal}] = Enum.filter(results, &match?({:error, _}, &1))
      assert refusal =~ "stale"
      assert git!(root, ["rev-list", "--count", "#{before}..main"]) == "1"
    end
  end
end
