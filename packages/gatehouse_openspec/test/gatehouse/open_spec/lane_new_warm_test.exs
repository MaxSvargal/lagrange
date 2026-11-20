defmodule Gatehouse.OpenSpec.LaneNewWarmTest do
  # protects: a new lane is warmed from its checkout, so its links resolve and its check passes at creation, and a failed warm step is a note and not a failed lane (testing/FR-1339)
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{LaneNew, Warm}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A checkout with a native dependency `nif`; `so:` says whether its shared object is built, `fail:`
  # whether the `mix` stub refuses `deps.compile`. The stub logs each call in `mix.log`.
  defp checkout(dir, opts) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub = Path.join(bin, "mix")

    File.write!(stub, """
    #!/bin/sh
    echo "$*" >>#{dir}/mix.log
    if [ "$1" = deps.compile ]; then
      #{if opts[:fail], do: "echo refused >&2; exit 1", else: "mkdir -p deps/$2/priv; echo elf > deps/$2/priv/$2_nif.so"}
    fi
    exit 0
    """)

    File.chmod!(stub, 0o755)

    main = Path.join(dir, "repo")
    config(main, [])
    put(main, "mix.exs", "")
    put(main, "mix.lock", "%{}\n")
    git_init(main)
    commit(main, "init")

    File.mkdir_p!(Path.join(main, "deps/nif/c_src"))
    File.mkdir_p!(Path.join(main, "deps/nif/priv"))

    if Keyword.get(opts, :so, true),
      do: File.write!(Path.join(main, "deps/nif/priv/nif_nif.so"), "elf")

    File.mkdir_p!(Path.join(main, "_build/test/lib/nif"))
    File.ln_s!("../../../../deps/nif/priv", Path.join(main, "_build/test/lib/nif/priv"))

    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}]
    {main, env, Path.join(dir, "wt/one")}
  end

  defp compiles(dir) do
    case File.read(Path.join(dir, "mix.log")) do
      {:ok, log} -> log |> String.split("\n", trim: true) |> Enum.filter(&(&1 =~ "deps.compile"))
      _ -> []
    end
  end

  @tag scenario: "testing/FR-1339/S1"
  test "a created lane passes the check and its links resolve", %{tmp_dir: dir} do
    {main, env, wt} = checkout(dir, [])

    assert {:ok, path} = LaneNew.create(main, "one", dir: wt, env: env)
    assert Warm.check(path) == []
    assert File.exists?(Path.join(path, "_build/test/lib/nif/priv/nif_nif.so"))
    assert compiles(dir) == []
  end

  @tag scenario: "testing/FR-1339/S2"
  test "a missing artifact is built in the lane, for that dependency alone", %{tmp_dir: dir} do
    {main, env, wt} = checkout(dir, so: false)

    assert {:ok, path} = LaneNew.create(main, "one", dir: wt, env: env)
    assert compiles(dir) == ["deps.compile nif --force"]
    assert Warm.check(path) == []
  end

  @tag scenario: "testing/FR-1339/S3"
  test "a refused warm step is a note on stderr and the lane still exists", %{tmp_dir: dir} do
    {main, env, wt} = checkout(dir, so: false, fail: true)

    stderr =
      capture_io(:stderr, fn ->
        assert {:ok, path} = LaneNew.create(main, "one", dir: wt, env: env)
        assert File.dir?(path)
      end)

    assert stderr =~ "deps.compile nif"
  end
end
