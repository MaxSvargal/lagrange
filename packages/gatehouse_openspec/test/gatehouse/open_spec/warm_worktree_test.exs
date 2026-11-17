defmodule Gatehouse.OpenSpec.WarmWorktreeTest do
  # protects: a worktree's build is warm, and a missing dependency artifact is refused within seconds (testing/FR-1326, testing/FR-1327)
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
end
