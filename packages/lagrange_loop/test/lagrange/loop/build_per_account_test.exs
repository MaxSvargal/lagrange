# protects: deployment/FR-494 a coder running as another account builds in its own build root of the slot, and the runner's compile never meets a build file another account owns; deployment/FR-9345 a build root of the coder's name holding another account's files is copied again; coding-loop/FR-1979 a turn copies none of the slot's deps tree nor a build file; coding-loop/FR-10191 a kept build root's link that resolves to nothing is pointed at the worktree's target before each turn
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
    if opts[:mix], do: File.write!(Path.join(shim, "mix"), opts[:mix])
    if opts[:mix], do: File.chmod!(Path.join(shim, "mix"), 0o755)
    path = if opts[:foreign], do: ~s(PATH="#{shim}:$PATH"; export PATH\n), else: ""
    File.write!(sudo, "#!/bin/sh\n#{path}shift 3\nexec \"$@\"\n")

    File.write!(cli, """
    #!/bin/sh
    echo "$MIX_BUILD_ROOT" > "#{seen}"
    #{opts[:run]}
    env > "#{seen}.env"
    echo '{"type":"result","session_id":"s1","result":"done","structured_output":{}}'
    """)

    for exe <- [sudo, cli], do: File.chmod!(exe, 0o755)

    assert {:ok, _} =
             Cli.turn(request(work), [executable: cli, sudo: sudo] ++ Keyword.get(opts, :cli, []))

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

  describe "deployment/FR-9345/S1" do
    @describetag scenario: "deployment/FR-9345/S1"

    # rs190b on 178 on 2026-12-15: the lane's `_build/as-dev2bel` was cloned
    # from the runner's checkout, its files the gate account's, and every
    # mix call as dev2bel failed "not owner" on a `.app` file.
    test "a root of this account's name holding another account's files is made again",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      manifest = "test/lib/app/.mix/compile.elixir"
      root = Path.join(work, "_build/as-#{me()}")
      put(Path.join(work, "mix.lock"), "%{a: 1}\n")
      put(Path.join(work, "_build/" <> manifest), "runner's")

      turn(dir, work)
      put(Path.join(root, manifest), "cloned from another account")

      turn(dir, work, foreign: true)
      assert File.read!(Path.join(root, manifest)) == "runner's"
    end
  end

  describe "coding-loop/FR-10151/S1" do
    @describetag scenario: "coding-loop/FR-10151/S1"

    # Lanes on 178 on 2026-12-14 and 15: `_build/test/lib/x/priv -> ../../../../apps/x/priv`
    # pointed one directory too high once copied under `_build/as-USER/test`.
    test "a relative link of the build tree still resolves in the account's copy",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      put(Path.join(work, "apps/app/priv/seed.csv"), "rows")
      put(Path.join(work, "_build/test/lib/app/ebin/app.app"))
      File.ln_s!("../../../../apps/app/priv", Path.join(work, "_build/test/lib/app/priv"))
      File.ln_s!("/abs/elsewhere", Path.join(work, "_build/test/lib/app/abs"))

      root = turn(dir, work)

      assert File.read!(Path.join(root, "test/lib/app/priv/seed.csv")) == "rows"
      assert File.read_link!(Path.join(root, "test/lib/app/abs")) == "/abs/elsewhere"
    end
  end

  describe "coding-loop/FR-10191/S1" do
    @describetag scenario: "coding-loop/FR-10191/S1"

    # 178 on 2026-12-18: `_build/as-dev3bel/test/lib/localize/priv -> ../../../../deps/localize/priv`
    # in a kept root resolved to `_build/deps`, and the commit hook's compile failed.
    test "a kept root's link that resolves to nothing is pointed at the worktree's target",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      put(Path.join(work, "mix.lock"), "%{a: 1}\n")
      put(Path.join(work, "deps/app/priv/seed.csv"), "rows")
      put(Path.join(work, "_build/test/lib/app/ebin/app.app"))
      File.ln_s!("../../../../deps/app/priv", Path.join(work, "_build/test/lib/app/priv"))

      root = turn(dir, work)
      link = Path.join(root, "test/lib/app/priv")
      File.rm!(link)
      File.ln_s!("../../../../deps/app/priv", link)

      assert turn(dir, work) == root
      assert File.read!(Path.join(link, "seed.csv")) == "rows"
    end

    # RESHER slots on 178 on 2026-12-19: links into a `lagrange-mix` deps cache that was gone.
    test "a kept root's absolute link into a gone cache follows the worktree's repointed link",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      own = Path.join(work, "deps/app/priv")
      put(Path.join(work, "mix.lock"), "%{a: 1}\n")
      put(Path.join(own, "seed.csv"), "rows")
      put(Path.join(work, "_build/test/lib/app/ebin/app.app"))
      File.ln_s!(own, Path.join(work, "_build/test/lib/app/priv"))

      root = turn(dir, work)
      link = Path.join(root, "test/lib/app/priv")
      File.rm!(link)
      File.ln_s!(Path.join(dir, "cache/deps-gone/deps/app/priv"), link)

      assert turn(dir, work) == root
      assert File.read!(Path.join(link, "seed.csv")) == "rows"
    end
  end

  describe "coding-loop/FR-10151/S2" do
    @describetag scenario: "coding-loop/FR-10151/S2"

    test "a turn as another account gets the loop's host profile and the agent actor",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      File.mkdir_p!(work)

      turn(dir, work, cli: [loop_host: "/home/gate/.config/lagrange/loop_host.exs"])
      env = File.read!(Path.join(dir, "seen.env"))

      assert env =~ "LAGRANGE_LOOP_HOST=/home/gate/.config/lagrange/loop_host.exs\n"
      assert env =~ "GATEHOUSE_ACTOR=agent\n"
      assert env =~ "GIT_CONFIG_VALUE_0=*\n"
    end
  end

  describe "coding-loop/FR-1979/S1" do
    @describetag scenario: "coding-loop/FR-1979/S1"

    test "a turn copies no deps file another account owns, nor a _build file",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      fetch = Path.join(work, "deps/lagrange/.fetch")
      beam = Path.join(work, "_build/test/lib/app/ebin/a.beam")
      mine = Path.join(work, "_build/as-dev2/test/lib/app/ebin/a.beam")

      for {file, text} <- [{fetch, "lock"}, {beam, "beam"}, {mine, "coder's"}],
          do: put(file, text)

      before = for f <- [fetch, beam, mine], into: %{}, do: {f, File.stat!(f).inode}

      turn(dir, work, foreign: true)

      for f <- [fetch, beam, mine], do: assert(File.stat!(f).inode == before[f], f)
      assert File.read!(fetch) == "lock"
      assert File.ls!(Path.dirname(fetch)) == [".fetch"]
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

  describe "coding-loop/FR-10457/S1" do
    @describetag scenario: "coding-loop/FR-10457/S1"

    # 305 loop sessions in the week to 2026-12-19: Phoenix's compile alias
    # `File.cp!`s its core_components template into deps/phoenix/priv and
    # failed "not owner" on the copy another account made.
    test "a turn makes Phoenix's template target its own, contents kept", %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      target = Path.join(work, "deps/phoenix/priv/templates/phx.gen.live/core_components.ex.eex")
      put(target, "template")
      inode = File.stat!(target).inode

      turn(dir, work)
      assert File.stat!(target).inode == inode

      turn(dir, work, foreign: true)
      refute File.stat!(target).inode == inode
      assert File.read!(target) == "template"
      assert File.ls!(Path.dirname(target)) == ["core_components.ex.eex"]
    end

    # RESHER run 95b4c87b on 2026-12-20: `mix format` as dev1bel failed
    # "File.CopyError ... deps/phoenix/priv/templates/...: not owner" after
    # another account had written the target during the turn.
    test "each mix of the turn makes the target its own again, after another account wrote it",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work")
      t = "deps/phoenix/priv/templates/phx.gen.live/core_components.ex.eex"
      put(Path.join(work, t), "template")
      stolen = Path.join(dir, "stolen")
      exit = Path.join(dir, "mix-exit")

      mix = """
      #!/bin/sh
      [ "$(ls -i #{t})" != "$(cat #{stolen})" ] ||
        { echo "** (File.CopyError) could not copy to #{t}: not owner" >&2; exit 1; }
      """

      run =
        "cp #{t} #{t}.x && mv -f #{t}.x #{t}; ls -i #{t} > #{stolen}; mix format; echo $? > #{exit}"

      turn(dir, work, foreign: true, mix: mix, run: run)

      assert File.read!(exit) == "0\n"
      assert File.read!(Path.join(work, t)) == "template"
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
