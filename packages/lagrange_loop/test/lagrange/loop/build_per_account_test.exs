# protects: deployment/FR-494 a coder running as another account builds in its own build root of the slot, and the runner's compile never meets a build file another account owns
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
  defp turn(dir, work) do
    seen = Path.join(dir, "seen")
    sudo = Path.join(dir, "sudo")
    cli = Path.join(dir, "claude")
    File.write!(sudo, "#!/bin/sh\nshift 3\nexec \"$@\"\n")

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
