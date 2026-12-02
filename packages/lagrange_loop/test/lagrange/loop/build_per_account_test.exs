# protects: deployment/FR-494 a coder running as another account builds in its own build root of the slot, and the runner's compile never meets a build file another account owns; coding-loop/FR-1979 a turn owns the deps files another account left in the slot and never takes a build file
defmodule Lagrange.Loop.BuildPerAccountTest do
  @moduledoc """
  On dev1 on 2026-11-21 RESHER run 91 failed to prepare its slot: "could not
  touch .../_build/test/lib/gatehouse/.mix/compile.elixir: not owner". The
  coder runs as `dev2` (`coding-loop/FR-240`) and had compiled into the
  slot's `_build`; Mix stamps a manifest with explicit times, which only the
  file's owner may do, so the runner `dev1` could not compile there again.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Agent.Cli
  alias Lagrange.Loop.Slot

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp request(cwd),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: cwd,
      model: [model: "haiku"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end,
      as: "dev2"
    }

  # A turn as `dev2` through a sudo that runs the command as this account;
  # the CLI prints its `MIX_BUILD_ROOT`.
  # With `foreign: true` the turn's `id -u` answers 0, so every file of this
  # account in the worktree stands for a file another account owns.
  defp turn(dir, work, opts \\ []) do
    seen = Path.join(dir, "seen")
    sudo = Path.join(dir, "sudo")
    cli = Path.join(dir, "claude")
    shim = Path.join(dir, "shim")
    File.mkdir_p!(shim)
    id = System.find_executable("id")

    File.write!(
      Path.join(shim, "id"),
      "#!/bin/sh\n[ \"$1\" = -u ] && { echo 0; exit 0; }\nexec #{id} \"$@\"\n"
    )

    File.chmod!(Path.join(shim, "id"), 0o755)
    path = if opts[:foreign], do: ~s(PATH="#{shim}:$PATH"; export PATH\n), else: ""
    File.write!(sudo, "#!/bin/sh\n#{path}shift 3\nexec \"$@\"\n")

    File.write!(cli, """
    #!/bin/sh
    echo "$MIX_BUILD_ROOT" > "#{seen}"
    echo '{"type":"result","session_id":"s1","result":"done","structured_output":{}}'
    """)

    for exe <- [sudo, cli], do: File.chmod!(exe, 0o755)
    assert {:ok, _} = Cli.turn(request(work), executable: cli, sudo: sudo)
    seen |> File.read!() |> String.trim()
  end

  defp me do
    {out, 0} = System.cmd("id", ["-un"])
    String.trim(out)
  end

  defp put(path, text \\ "x") do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  describe "deployment/FR-494/S1" do
    @describetag scenario: "deployment/FR-494/S1"

    test "a turn as another account builds under _build/as-USER of the worktree, seeded once",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      put(Path.join(work, "_build/test/lib/app/.mix/compile.elixir"), "runner's")
      root = Path.join(work, "_build/as-#{me()}")

      assert turn(dir, work) == root
      assert File.read!(Path.join(root, "test/lib/app/.mix/compile.elixir")) == "runner's"
      refute File.exists?(Path.join(root, "dev"))

      put(Path.join(root, "test/lib/app/.mix/compile.elixir"), "coder's")
      assert turn(dir, work) == root
      assert File.read!(Path.join(root, "test/lib/app/.mix/compile.elixir")) == "coder's"
    end

    test "the copy is made again when mix.lock moved or an earlier copy left no seed, else kept",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      manifest = "test/lib/app/.mix/compile.elixir"
      root = Path.join(work, "_build/as-#{me()}")
      put(Path.join(work, "mix.lock"), "%{a: 1}\n")
      put(Path.join(work, "_build/" <> manifest), "runner's, lock 1")

      # A copy from before the seed, or one cut short: no seed beside it.
      put(Path.join(root, manifest), "stale copy")
      put(Path.join(root, "test/lib/gone/ebin/gone.beam"))
      turn(dir, work)
      assert File.read!(Path.join(root, manifest)) == "runner's, lock 1"
      refute File.exists?(Path.join(root, "test/lib/gone"))

      put(Path.join(root, manifest), "coder's")
      turn(dir, work)
      assert File.read!(Path.join(root, manifest)) == "coder's"

      put(Path.join(work, "mix.lock"), "%{a: 2}\n")
      put(Path.join(work, "_build/" <> manifest), "runner's, lock 2")
      turn(dir, work)
      assert File.read!(Path.join(root, manifest)) == "runner's, lock 2"
      refute File.exists?(Path.join(root, ".copy-test"))
    end
  end

  describe "coding-loop/FR-1979/S1" do
    @describetag scenario: "coding-loop/FR-1979/S1"

    # RESHER slots on host 130 on 2026-12-02 held deps and _build files of
    # claude3, dev1 and dev2; a claude3 `mix format` failed with
    # File.CopyError "not owner": copying over a file and setting its mode
    # needs its ownership. The runner's `_build/test` stays the runner's: a
    # tree the coder took would be removed at the next switch (FR-494/S2).
    test "a turn makes its own copy of each deps file another account owns, never a _build file",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      fetch = Path.join(work, "deps/lagrange/.fetch")
      beam = Path.join(work, "_build/test/lib/app/ebin/a.beam")
      mine = Path.join(work, "_build/as-dev2/test/lib/app/ebin/a.beam")
      locked = Path.join(work, "deps/locked/mix.exs")

      for {file, text} <- [{fetch, "lock"}, {beam, "beam"}, {mine, "coder's"}, {locked, "x"}],
          do: put(file, text)

      File.chmod!(fetch, 0o640)
      old = {{2026, 11, 1}, {10, 0, 0}}
      File.touch!(fetch, old)
      File.chmod!(Path.dirname(locked), 0o555)
      on_exit(fn -> File.chmod(Path.dirname(locked), 0o755) end)
      before = for f <- [fetch, beam, mine, locked], into: %{}, do: {f, File.stat!(f).inode}

      turn(dir, work, foreign: true)

      assert File.stat!(fetch).inode != before[fetch]
      assert File.stat!(beam).inode == before[beam]
      assert File.read!(fetch) == "lock"
      assert File.stat!(fetch).mtime == old
      assert Bitwise.band(File.stat!(fetch).mode, 0o777) == 0o640
      assert File.stat!(mine).inode == before[mine]
      assert File.stat!(locked).inode == before[locked]
      assert File.ls!(Path.dirname(fetch)) == [".fetch"]
      assert File.ls!(Path.dirname(locked)) == ["mix.exs"]
    end

    test "files the turn's account owns are left as they are", %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      fetch = Path.join(work, "deps/lagrange/.fetch")
      put(fetch)
      inode = File.stat!(fetch).inode

      turn(dir, work)

      assert File.stat!(fetch).inode == inode
    end
  end

  describe "deployment/FR-494/S2" do
    @describetag scenario: "deployment/FR-494/S2"

    # Every file here is this account's, so with uid 0 they all stand for
    # files another account owns.
    test "build trees holding another account's files are removed, the coder's root kept",
         %{tmp_dir: dir} do
      put(Path.join(dir, "_build/test/lib/gatehouse/.mix/compile.elixir"))
      put(Path.join(dir, "_build/test/lib/gatehouse/ebin/a.beam"))
      put(Path.join(dir, "_build/test/consolidated/b.beam"))
      put(Path.join(dir, "_build/as-dev2/test/lib/gatehouse/ebin/a.beam"))

      assert Enum.sort(Slot.own_build(dir, "0")) ==
               ["_build/test/consolidated", "_build/test/lib/gatehouse"]

      refute File.exists?(Path.join(dir, "_build/test/lib/gatehouse"))
      assert File.exists?(Path.join(dir, "_build/as-dev2/test/lib/gatehouse/ebin/a.beam"))
    end

    test "trees this account owns stay", %{tmp_dir: dir} do
      put(Path.join(dir, "_build/test/lib/gatehouse/ebin/a.beam"))
      {uid, 0} = System.cmd("id", ["-u"])

      assert Slot.own_build(dir, String.trim(uid)) == []
      assert File.exists?(Path.join(dir, "_build/test/lib/gatehouse/ebin/a.beam"))
      assert Slot.own_build(Path.join(dir, "none"), "0") == []
    end
  end
end
