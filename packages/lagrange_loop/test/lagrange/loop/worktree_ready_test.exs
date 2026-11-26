defmodule Lagrange.Loop.WorktreeReadyTest do
  # protects: coding-loop/FR-832 a loop worktree is ready after the loop placed it, and ready: false skips the check
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Worktree

  @mismatch """
  Unchecked dependencies for environment test:
  * ash (Hex package)
    lock mismatch: the dependency is out of date. To fetch locked version run "mix deps.get"
  """

  # The preparation's and the check's `mix`: each call goes to the test;
  # `deps.get` answers from `fetches` in turn (the preparation's first),
  # and `deps.loadpaths` passes only after a `deps.get` that passed.
  defp mix_stub(fetches) do
    test = self()
    {:ok, left} = Agent.start_link(fn -> fetches end)

    fn ["mix" | args], dir, _env ->
      send(test, {:mix, args})

      case args do
        ["deps.get"] ->
          {out, status} = Agent.get_and_update(left, fn [f | rest] -> {f, rest} end)

          if status == 0,
            do: File.write!(Path.join(dir, ".fetched"), ""),
            else: File.rm(Path.join(dir, ".fetched"))

          {out, status}

        ["deps.loadpaths" | _] ->
          if File.exists?(Path.join(dir, ".fetched")), do: {"", 0}, else: {@mismatch, 1}

        _other ->
          {"", 0}
      end
    end
  end

  defp mix_calls do
    receive do
      {:mix, args} -> [args | mix_calls()]
    after
      0 -> []
    end
  end

  test "a placed loop worktree is checked against its lock after its preparation", %{dir: dir} do
    root = repo!(dir, %{})
    path = Path.join(dir, "wt")

    assert :ok = Worktree.create(root, path, "loop/x/1", "main", cmd: mix_stub([{"", 0}]))

    assert mix_calls() == [
             ["deps.get"],
             ["compile"],
             ["gatehouse.githooks"],
             ["deps.loadpaths", "--no-compile"]
           ]
  end

  test "a loop worktree whose fetch does not mend its lock is refused, naming the cause",
       %{dir: dir} do
    root = repo!(dir, %{})
    path = Path.join(dir, "wt")
    stub = mix_stub([{"", 0}, {"Failed to fetch ash\n", 1}])

    # The preparation's fetch passes, then the lock moves under the worktree.
    moved = fn
      ["mix", "deps.loadpaths" | _] = argv, wt, env ->
        File.rm(Path.join(wt, ".fetched"))
        stub.(argv, wt, env)

      argv, wt, env ->
        stub.(argv, wt, env)
    end

    assert {:error, {:not_ready, line}} =
             Worktree.create(root, path, "loop/x/1", "main", cmd: moved)

    assert line =~ "dependencies do not match mix.lock after one mix deps.get"
    assert line =~ "Failed to fetch ash"
  end

  test "ready: false places the worktree with no check", %{dir: dir} do
    root = repo!(dir, %{})
    path = Path.join(dir, "wt")

    assert :ok =
             Worktree.create(root, path, "loop/x/1", "main",
               cmd: mix_stub([{"", 0}]),
               ready: false
             )

    refute ["deps.loadpaths", "--no-compile"] in mix_calls()
  end
end
