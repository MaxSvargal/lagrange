# protects: deployment/FR-525 a slot taken for a run whose turns may go to a pool user is shared with the pool's group before the coder starts, its prepared event counting the repairs; an owner's own run leaves the slot as it is
defmodule Lagrange.Loop.SlotShareTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HostProfile, Slot, Worktree}
  alias Lagrange.Loop.Store.Event

  require Ash.Query

  setup %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    pool = %{dir: Path.join(dir, "slots"), size: 1, warm: Path.join(dir, "warm")}
    File.mkdir_p!(pool.dir)
    File.chmod!(pool.dir, 0o2775)

    # A slot an earlier loop left, shared once, then drifted: a file without group
    # write and a directory without set-group-ID, as a hand command with umask 022 leaves them.
    {:ok, slot} =
      Worktree.create(root, "unused", "loop/c/0", "main",
        slots: pool,
        owner: "earlier",
        prepare: false
      )

    Slot.share(slot)
    Slot.return(slot, "main")
    file = Path.join(slot, "lib/app.ex")
    File.chmod!(file, 0o644)
    File.chmod!(Path.dirname(file), 0o755)
    # The index learns the drifted file and is written after it, so the take's reset finds the
    # file clean, not racily clean, and does not rewrite it with the process umask.
    File.touch!(file, System.os_time(:second) - 3600)
    {_, 0} = System.cmd("git", ["update-index", "-q", "--refresh"], cd: slot)

    {:ok, root: root, pool: pool, slot: slot, app: file}
  end

  defp profile!(dir, accounts) do
    path = Path.join(dir, "loop_host.exs")
    File.write!(path, inspect(root: Path.join(dir, "host_root"), accounts: accounts))
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  defp mode(path), do: Bitwise.band(File.stat!(path).mode, 0o7777)

  # The coder stub records the modes it finds when the turn starts.
  defp seen(root, pool, profile) do
    test = self()

    record = fn request ->
      file = Path.join(request.cwd, "lib/app.ex")
      send(test, {:modes, mode(file), mode(Path.dirname(file))})
    end

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, run: record}],
        profile: profile,
        slots: pool
      )

    assert_received {:modes, file, lib}
    {file, lib}
  end

  defp prepared(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "prepared")
    |> Ash.read!()
    |> Enum.map(& &1.data)
  end

  defp take(root, pool, share) do
    stub = fn ["mix" | _], _dir, _env -> {"", 0} end

    Worktree.create(root, "unused", "loop/c/9", "main",
      slots: pool,
      owner: Ecto.UUID.generate(),
      cmd: stub,
      share: share
    )
  end

  describe "deployment/FR-525/S1" do
    @describetag scenario: "deployment/FR-525/S1"

    test "a run whose turns may go to a pool user finds the slot shared when its coder starts",
         %{root: root, pool: pool, dir: dir, app: file} do
      profile =
        profile!(dir, [
          [name: "one", dir: Path.join(dir, "one")],
          [name: "two", user: "dev2"]
        ])

      assert seen(root, pool, profile) == {0o664, 0o2775}
      assert File.stat!(file).gid == File.stat!(pool.dir).gid
    end

    test "the take's prepared event counts the entries it repaired", %{root: root, pool: pool} do
      assert {:ok, _slot} = take(root, pool, true)
      assert [%{"repaired" => 2}] = prepared(root)
    end
  end

  describe "deployment/FR-525/S2" do
    @describetag scenario: "deployment/FR-525/S2"

    test "an owner's own run finds the slot as it was left", %{
      root: root,
      pool: pool,
      dir: dir
    } do
      profile = profile!(dir, [[name: "one", dir: Path.join(dir, "one")]])
      assert seen(root, pool, profile) == {0o644, 0o755}
    end

    test "the take's prepared event holds no repair count", %{root: root, pool: pool, app: file} do
      assert {:ok, _slot} = take(root, pool, false)
      assert [data] = prepared(root)
      refute Map.has_key?(data, "repaired")
      assert mode(file) == 0o644
    end
  end
end
