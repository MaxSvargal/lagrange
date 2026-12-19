defmodule Gatehouse.OpenSpec.WarmWorktreeTest do
  # protects: a worktree's build is warm, and a missing dependency artifact is refused within seconds (testing/FR-1326, testing/FR-1327); a dangling build link is pointed at the worktree's own deps/ (coding-loop/FR-10191)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.Warm

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A tree with one native dependency (`nif`, with `c_src`) whose `_build` priv links into `deps/`.
  defp tree(dir, opts \\ []) do
    File.mkdir_p!(Path.join(dir, "deps/nif/c_src"))
    File.mkdir_p!(Path.join(dir, "deps/pure/lib"))
    lib = Path.join(dir, "_build/test/lib")
    File.mkdir_p!(Path.join(lib, "nif"))
    File.mkdir_p!(Path.join(lib, "pure"))

    if Keyword.get(opts, :priv, true), do: File.mkdir_p!(Path.join(dir, "deps/nif/priv"))
    File.ln_s!("../../../../deps/nif/priv", Path.join(lib, "nif/priv"))

    if Keyword.get(opts, :priv, true) and Keyword.get(opts, :so, true),
      do: File.write!(Path.join(dir, "deps/nif/priv/nif_nif.so"), "elf")

    dir
  end

  @tag scenario: "testing/FR-1327/S1"
  test "a warm tree passes", %{tmp_dir: dir} do
    assert Warm.check(tree(dir)) == []
  end

  @tag scenario: "testing/FR-1327/S2"
  test "a dangling priv link names the dependency and the fix", %{tmp_dir: dir} do
    tree(dir, priv: false)
    assert [%{dep: "nif", kind: :dangling, fix: fix}] = Warm.check(dir)
    assert fix =~ "mix gatehouse.worktree.warm"

    assert_raise Mix.Error, ~r/nif.*mix gatehouse\.worktree\.warm/s, fn ->
      Mix.Tasks.Gatehouse.Worktree.Check.run([dir])
    end
  end

  @tag scenario: "testing/FR-1327/S3"
  test "a native dependency with an empty priv/ is refused with its compile command", %{
    tmp_dir: dir
  } do
    tree(dir, so: false)

    assert [%{dep: "nif", kind: :no_shared_object, fix: "mix deps.compile nif --force"}] =
             Warm.check(dir)
  end

  @tag scenario: "testing/FR-1327/S4"
  test "the check starts no mix, also over 300 dependencies", %{tmp_dir: dir} do
    tree(dir)
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    started = Path.join(dir, "mix-started")
    File.write!(Path.join(bin, "mix"), "#!/bin/sh\ntouch #{started}\nexit 1\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)

    for n <- 1..300 do
      File.mkdir_p!(Path.join(dir, "deps/d#{n}/lib"))
      File.mkdir_p!(Path.join(dir, "_build/test/lib/d#{n}/ebin"))
    end

    elixir = System.find_executable("elixir")
    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
    code = "[] = Gatehouse.OpenSpec.Warm.check(hd(System.argv()))"

    {_, 0} =
      System.cmd(elixir, paths ++ ["-e", code, dir],
        env: [{"PATH", bin <> ":" <> System.get_env("PATH")}],
        stderr_to_stdout: true
      )

    refute File.exists?(started)
  end

  # guards: the check stops at a native dependency's first artifact and walks no whole `priv/` tree,
  # the full recursive glob that took 5 s on a loaded Mac and failed the prepush's 1 s budget (gates/FR-026)
  @tag scenario: "testing/FR-1327/S4"
  test "a built dependency costs a few listings, however much its priv/ ships", %{tmp_dir: dir} do
    tree(dir)

    for n <- 1..50 do
      assets = Path.join(dir, "deps/nif/priv/assets/a#{n}")
      File.mkdir_p!(assets)
      for m <- 1..20, do: File.write!(Path.join(assets, "f#{m}.js"), "")
    end

    # 1: listings, 2: entries listed.
    seen = :counters.new(2, [])

    ls = fn path ->
      result = File.ls(path)
      :counters.add(seen, 1, 1)
      with {:ok, names} <- result, do: :counters.add(seen, 2, length(names))
      result
    end

    assert Warm.check(dir, ls: ls) == []
    assert :counters.get(seen, 1) > 0, "the check listed no directory: it globs priv/ again"
    entries = :counters.get(seen, 2)
    assert entries <= 10, "the check listed #{entries} entries for one built dependency"
  end

  @tag scenario: "coding-loop/FR-10191/S1"
  test "a dangling link of each build root is pointed at the worktree's own deps/", %{
    tmp_dir: dir
  } do
    tree(dir)
    File.mkdir_p!(Path.join(dir, "deps/pure/include"))
    gone = Path.join(dir, "cache/deps-gone/deps")
    test_link = Path.join(dir, "_build/test/lib/pure/include")
    as_link = Path.join(dir, "_build/as-dev2/test/lib/nif/priv")
    kept = Path.join(dir, "_build/test/lib/pure/elsewhere")
    File.mkdir_p!(Path.dirname(as_link))
    File.ln_s!(Path.join(gone, "pure/include"), test_link)
    File.ln_s!("../../../../deps/nif/priv", as_link)
    File.ln_s!(Path.join(gone, "pure/missing"), kept)

    assert Enum.sort(Warm.relink(dir)) == Enum.sort([test_link, as_link])
    assert File.read_link!(test_link) == Path.join(dir, "deps/pure/include")
    assert File.read!(Path.join(as_link, "nif_nif.so")) == "elf"
    assert File.read_link!(kept) == Path.join(gone, "pure/missing")
    assert Warm.relink(dir) == []
  end

  @tag scenario: "testing/FR-1327/S3"
  test "a priv/ holding only a dot file is not built", %{tmp_dir: dir} do
    tree(dir, so: false)
    File.write!(Path.join(dir, "deps/nif/priv/.gitkeep"), "")
    assert [%{dep: "nif", kind: :no_shared_object}] = Warm.check(dir)
  end

  # A repository whose main checkout holds the built tree, a linked worktree `wt` of it, and a `mix` stub
  # that records its arguments in `mix.log` and, for `deps.compile DEP`, builds `deps/DEP/priv/DEP.so`.
  defp repo(dir, opts \\ []) do
    main = Path.join(dir, "deep/main")
    File.mkdir_p!(main)
    init_repo(main)
    File.write!(Path.join(main, "mix.lock"), "%{}\n")
    File.write!(Path.join(main, "mix.exs"), "")
    tree(main, opts)

    # Mix writes a link through a linked `deps/` by a path that leaves the checkout; from a sibling at
    # another depth it dangles.
    File.mkdir_p!(Path.join(dir, "shared/deps/ext/priv"))
    File.write!(Path.join(dir, "shared/deps/ext/priv/ext.bin"), "x")
    File.mkdir_p!(Path.join(main, "_build/test/lib/ext"))

    File.ln_s!(
      "../../../../../../shared/deps/ext/priv",
      Path.join(main, "_build/test/lib/ext/priv")
    )

    git(main, ~w(add mix.lock mix.exs))
    git(main, ["commit", "-q", "-m", "init"])
    wt = Path.join(dir, "wt")
    git(main, ["worktree", "add", "-q", "-b", "lane/x", wt])
    mix = Path.join(dir, "bin/mix")
    File.mkdir_p!(Path.dirname(mix))

    File.write!(mix, """
    #!/bin/sh
    echo "$MIX_ENV $*" >>#{dir}/mix.log
    case "$1" in
      deps.compile) mkdir -p deps/$2/priv; echo elf >deps/$2/priv/$2.so ;;
    esac
    """)

    File.chmod!(mix, 0o755)
    %{main: main, wt: wt, mix: mix, log: Path.join(dir, "mix.log")}
  end

  defp init_repo(root) do
    git(root, ~w(init -q -b main))
    git(root, ~w(config user.email t@example.com))
    git(root, ~w(config user.name t))
    git(root, ~w(config commit.gpgsign false))
  end

  defp git(root, args),
    do: {_, 0} = System.cmd("git", ["-C", root | args], stderr_to_stdout: true)

  defp mix_calls(log), do: if(File.exists?(log), do: File.read!(log), else: "")

  @tag scenario: "testing/FR-1326/S1"
  test "a lock-equal sibling is copied whole, its links resolve and nothing compiles", %{
    tmp_dir: dir
  } do
    r = repo(dir)
    assert {:ok, %{copied: true, compiled: []}} = Warm.warm(r.wt, from: r.main, mix: r.mix)
    assert File.regular?(Path.join(r.wt, "deps/nif/priv/nif_nif.so"))
    assert File.exists?(Path.join(r.wt, "_build/test/lib/nif/priv"))
    assert File.regular?(Path.join(r.wt, "_build/test/lib/ext/priv/ext.bin"))
    assert Warm.check(r.wt) == []
    assert mix_calls(r.log) == ""

    assert File.read!(Path.join(r.wt, "_build/gatehouse_prepared")) =~
             ~r/\A[0-9a-f]{64} test deps.get,compile\n\z/
  end

  @tag scenario: "testing/FR-1326/S1"
  test "the Mix task warms the worktree and refuses an unknown sibling", %{tmp_dir: dir} do
    r = repo(dir)
    Mix.Tasks.Gatehouse.Worktree.Warm.run([r.wt, "--from", r.main])
    assert Warm.check(r.wt) == []

    assert_raise Mix.Error, ~r/no _build/, fn ->
      Mix.Tasks.Gatehouse.Worktree.Warm.run([r.wt, "--from", dir])
    end
  end

  @tag scenario: "testing/FR-1326/S2"
  test "a missing artifact is built, for that dependency alone", %{tmp_dir: dir} do
    r = repo(dir)
    File.mkdir_p!(Path.join(r.main, "deps/brotli/c_src"))
    File.mkdir_p!(Path.join(r.main, "deps/brotli/priv"))
    File.mkdir_p!(Path.join(r.main, "_build/test/lib/brotli"))

    File.ln_s!(
      "../../../../deps/brotli/priv",
      Path.join(r.main, "_build/test/lib/brotli/priv")
    )

    assert {:ok, %{copied: true, compiled: ["brotli"]}} =
             Warm.warm(r.wt, from: r.main, mix: r.mix)

    assert mix_calls(r.log) == "test deps.compile brotli --force\n"
    assert Warm.check(r.wt) == []
  end

  @tag scenario: "testing/FR-1326/S2"
  test "an artifact the compile does not produce is an error naming the dependency", %{
    tmp_dir: dir
  } do
    r = repo(dir)
    File.mkdir_p!(Path.join(r.main, "deps/brotli/c_src"))
    File.mkdir_p!(Path.join(r.main, "deps/brotli/priv"))
    File.write!(r.mix, "#!/bin/sh\nexit 0\n")

    assert {:error, message} = Warm.warm(r.wt, from: r.main, mix: r.mix)
    assert message =~ "brotli"
  end

  @tag scenario: "testing/FR-1326/S3"
  test "a different lock falls back to a cold preparation and copies no build", %{tmp_dir: dir} do
    r = repo(dir)
    File.write!(Path.join(r.main, "mix.lock"), "%{\"x\" => 1}\n")

    stderr =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        assert {:ok, %{copied: false, compiled: []}} = Warm.warm(r.wt, from: r.main, mix: r.mix)
      end)

    assert stderr =~ "mix.lock differs"
    refute File.exists?(Path.join(r.wt, "_build/test"))
    assert mix_calls(r.log) == "test deps.get\ntest compile\n"

    assert File.read!(Path.join(r.wt, "_build/gatehouse_prepared")) =~
             ~r/\A[0-9a-f]{64} test deps.get,compile\n\z/
  end

  @tag scenario: "testing/FR-1326/S4"
  test "a refresh copies nothing and touches no source", %{tmp_dir: dir} do
    r = repo(dir)
    assert {:ok, %{copied: true}} = Warm.warm(r.wt, from: r.main, mix: r.mix)
    File.write!(Path.join(r.wt, "mix.exs"), "# an edit\n")
    File.write!(Path.join(r.wt, "_build/marker"), "kept")
    {before, 0} = System.cmd("git", ["-C", r.wt, "status", "--porcelain"])

    assert {:ok, %{copied: false, compiled: []}} = Warm.warm(r.wt, from: r.main, mix: r.mix)
    assert File.read!(Path.join(r.wt, "_build/marker")) == "kept"
    assert File.read!(Path.join(r.wt, "mix.exs")) == "# an edit\n"
    assert {^before, 0} = System.cmd("git", ["-C", r.wt, "status", "--porcelain"])
    assert mix_calls(r.log) == ""
  end

  @tag scenario: "testing/FR-1069/S2"
  test "a refresh after the session hook's full stamp copies nothing", %{tmp_dir: dir} do
    r = repo(dir)
    assert {:ok, %{copied: true}} = Warm.warm(r.wt, from: r.main, mix: r.mix)
    stamp = Path.join(r.wt, "_build/gatehouse_prepared")
    [key] = Regex.run(~r/\A[0-9a-f]{64} test/, File.read!(stamp))
    File.write!(stamp, key <> " deps.get,compile,gatehouse.githooks\n")
    File.write!(Path.join(r.wt, "_build/marker"), "kept")

    assert {:ok, %{copied: false, compiled: []}} = Warm.warm(r.wt, from: r.main, mix: r.mix)
    assert File.read!(Path.join(r.wt, "_build/marker")) == "kept"
    assert File.read!(stamp) == key <> " deps.get,compile,gatehouse.githooks\n"
  end

  @tag scenario: "testing/FR-1326/S5"
  test "a directory that is not a worktree, or a source with no _build, is refused and unchanged",
       %{
         tmp_dir: dir
       } do
    r = repo(dir)
    other = Path.join(dir, "plain")
    File.mkdir_p!(other)
    assert {:error, message} = Warm.warm(other, from: r.main, mix: r.mix)
    assert message =~ other
    refute File.exists?(Path.join(other, "_build"))

    File.rm_rf!(Path.join(r.main, "_build"))
    assert {:error, message} = Warm.warm(r.wt, from: r.main, mix: r.mix)
    assert message =~ r.main
    refute File.exists?(Path.join(r.wt, "deps"))
  end
end
