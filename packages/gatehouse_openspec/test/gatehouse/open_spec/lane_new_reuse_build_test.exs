defmodule Gatehouse.OpenSpec.LaneNewReuseBuildTest do
  # protects: a lane made from a built checkout compiles only what differs from it, in the session hook's githooks step or after it (testing/FR-9176); a lane for an account is copied and prepared by that account, once (testing/FR-12277)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{LaneNew, Warm}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mix_env Enum.map(
             ~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS),
             &{&1, nil}
           ) ++ [{"MIX_ENV", "test"}]

  @githooks """
  defmodule Mix.Tasks.Gatehouse.Githooks do
    use Mix.Task
    def run(_args), do: :ok
  end
  """

  defp project(root, app, body, deps \\ "[]") do
    module = app |> to_string() |> Macro.camelize()

    put(root, "mix.exs", """
    defmodule #{module}.MixProject do
      use Mix.Project
      def project, do: [app: :#{app}, version: "0.1.0", deps: #{deps}]
    end
    """)

    put(root, "lib/#{app}.ex", body)
  end

  # A product built in test whose dependency `hooks`, a path under `deps/` as a kit's packages
  # are, holds the `gatehouse.githooks` the session hook runs. Its compile-time config names
  # the checkout's directory and a regex.
  defp checkout(dir) do
    main = Path.join(dir, "repo")
    config(main, [])
    put(main, "mix.lock", "%{}\n")
    put(main, ".gitignore", "/_build/\n/deps/\n")

    put(
      main,
      "config/config.exs",
      ~s|import Config\nconfig :prod, root: Path.expand("..", __DIR__), pattern: ~r/x/\n|
    )

    project(
      main,
      :prod,
      """
      defmodule Prod do
        @root Application.compile_env(:prod, :root)
        def hi, do: {Hooks.hi(), @root}
      end
      """,
      ~s|[{:hooks, path: "deps/hooks"}]|
    )

    put(main, "lib/still.ex", "defmodule Still do\n  def hi, do: :hi\nend\n")

    git_init(main)
    commit(main, "init")

    project(
      Path.join(main, "deps/hooks"),
      :hooks,
      "defmodule Hooks do\n  def hi, do: :hi\nend\n" <> @githooks
    )

    assert {out, 0} = mix(main, ["compile"])
    assert out =~ "Compiling"
    hour_ago = System.os_time(:second) - 3600
    for beam <- Map.keys(beams(main)), do: File.touch!(Path.join(main, beam), hour_ago)
    main
  end

  defp mix(cd, args) do
    System.cmd("mix", args,
      cd: cd,
      env: Gatehouse.Tests.ChildEnv.env(@mix_env),
      stderr_to_stdout: true
    )
  end

  defp beams(dir, app \\ "*") do
    for path <- Path.wildcard(Path.join(dir, "_build/test/lib/#{app}/ebin/*.beam")),
        into: %{},
        do: {Path.relative_to(path, dir), File.stat!(path).mtime}
  end

  defp changed(wt, seed) do
    for {beam, mtime} <- beams(wt), beams(seed)[beam] != mtime, do: Path.basename(beam)
  end

  defp root_in(wt) do
    assert {out, 0} = mix(wt, ["run", "-e", "IO.write(elem(Prod.hi(), 1))"])
    out |> String.split("\n") |> List.last()
  end

  @tag scenario: "testing/FR-9176/S1"
  test "the lane compiles only what differs from the checkout and what read its directory", %{
    tmp_dir: dir
  } do
    main = checkout(dir)
    put(main, "lib/other.ex", "defmodule Other do\n  def hi, do: :hi\nend\n")
    assert {_out, 0} = mix(main, ["compile"])
    commit(main, "other")
    wt = Path.join(dir, "wt/one")

    assert {:ok, ^wt} = LaneNew.create(main, "one", base: "local", dir: wt, no_ready: true)
    assert beams(wt) == beams(main)
    put(wt, "lib/other.ex", "defmodule Other do\n  def hi, do: :ho\nend\n")
    assert {_out, 0} = mix(wt, ["compile"])
    assert changed(wt, main) == ["Elixir.Other.beam", "Elixir.Prod.beam"]
    assert root_in(wt) == Warm.physical(wt)
  end

  @tag subject: "testing/FR-9176/listing"
  test "testing/FR-9176 the copy reads no tracked file to list the config files",
       %{tmp_dir: dir} do
    main = checkout(dir)
    put(main, ".gitattributes", "*.txt filter=probe\n")
    put(main, "note.txt", "note\n")
    commit(main, "note")
    read = Path.join(dir, "read")
    wt = Path.join(dir, "wt/listed")
    git(main, ["worktree", "add", "-q", "--detach", wt])
    git(main, ["config", "filter.probe.clean", "touch '#{read}'; cat"])
    File.touch!(Path.join(main, "note.txt"), System.os_time(:second) - 60)

    assert :ok = LaneNew.clone_in(main, wt)
    refute File.exists?(read)
  end

  @tag scenario: "testing/FR-9176/S1"
  test "a lane from a seed copied out of another checkout compiles only what read its directory",
       %{tmp_dir: dir} do
    main = checkout(dir)
    seed = Path.join(dir, "seed")
    assert {_, 0} = System.cmd("cp", ["-a", main, seed])
    wt = Path.join(dir, "wt/two")

    assert {:ok, ^wt} = LaneNew.create(seed, "two", base: "local", dir: wt, no_ready: true)
    assert {_out, 0} = mix(wt, ["compile"])
    assert changed(wt, seed) == ["Elixir.Prod.beam"]
    assert root_in(wt) == Warm.physical(wt)
  end

  # As `lagrange-as`: the command runs with a fresh environment; its log is what the account did.
  defp account(dir, before \\ "") do
    helper = Path.join(dir, "lagrange-as")
    log = Path.join(dir, "as.log")

    File.write!(helper, """
    #!/bin/sh
    echo "$*" >> '#{log}'
    shift
    #{before}
    exec env -i HOME="$HOME" PATH="$PATH" "$@"
    """)

    File.chmod!(helper, 0o755)
    {[account: "lane", as: [helper: helper, sudo: nil]], log}
  end

  test "a lane for an account gets its build once, as that account", %{tmp_dir: dir} do
    main = checkout(dir)
    wt = Path.join(dir, "wt/mine")
    {as, log} = account(dir)
    opts = [base: "local", dir: wt, no_ready: true] ++ as

    assert {:ok, ^wt} = LaneNew.create(main, "mine", opts)

    lines = log |> File.read!() |> String.split("\n", trim: true)
    assert Enum.all?(lines, &String.starts_with?(&1, "lane "))
    build = Path.join(wt, "_build/test")

    assert [_] =
             for(line <- lines, line =~ "clone-tree", String.ends_with?(line, build), do: line)

    manifest = Path.join(build, "lib/prod/.mix/compile.elixir")
    assert Enum.any?(lines, &(&1 =~ "cp -p" and &1 =~ manifest))
    assert Enum.any?(lines, &(&1 =~ "safe.directory" and &1 =~ "SessionStart"))

    assert [] =
             Path.wildcard(Path.join(wt, "_build/test/lib/*/.mix/*.{lane,own}"), match_dot: true)

    assert {_out, 0} = mix(wt, ["compile"])
    assert changed(wt, main) == ["Elixir.Prod.beam"]
  end

  test "a lane its account cannot write is refused before the build is copied", %{tmp_dir: dir} do
    main = checkout(dir)
    wt = Path.join(dir, "wt/shut")
    {as, log} = account(dir, ~s|[ "$1" = test ] && exit 1|)
    opts = [base: "local", dir: wt, no_ready: true] ++ as

    note =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        assert {:error, message} = LaneNew.create(main, "shut", opts)
        assert message =~ "lane cannot write it"
        assert message =~ "umask 002"
      end)

    assert note =~ "so it cannot commit in #{wt}"
    refute File.read!(log) =~ "clone-tree"
    refute File.exists?(Path.join(wt, "_build"))
  end

  test "a module that read its place at compile time names the lane's",
       %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    config(main, [])
    put(main, "mix.lock", "%{}\n")
    put(main, ".gitignore", "/_build/\n/deps/\n")

    project(
      main,
      :prod,
      """
      defmodule Prod do
        @root Path.expand("..", __DIR__)
        def paths, do: [@root, Hooks.file(), Cwd.dir()]
      end
      """,
      ~s|[{:hooks, path: "packages/hooks"}]|
    )

    put(main, "lib/cwd.ex", "defmodule Cwd do\n  @dir File.cwd!()\n  def dir, do: @dir\nend\n")
    put(main, "lib/still.ex", "defmodule Still do\n  def hi, do: :hi\nend\n")

    project(
      Path.join(main, "packages/hooks"),
      :hooks,
      "defmodule Hooks do\n  def file, do: __ENV__.file\nend\n" <> @githooks
    )

    git_init(main)
    commit(main, "init")
    assert {_out, 0} = mix(main, ["compile"])
    hour_ago = System.os_time(:second) - 3600
    for beam <- Map.keys(beams(main)), do: File.touch!(Path.join(main, beam), hour_ago)
    wt = Path.join(dir, "wt/one")

    assert {:ok, ^wt} = LaneNew.create(main, "one", base: "local", dir: wt, no_ready: true)
    assert {out, 0} = mix(wt, ["run", "-e", ~s|IO.write(Enum.join(Prod.paths(), " "))|])

    root = Warm.physical(wt)

    assert out
           |> String.split("\n")
           |> List.last()
           |> String.split()
           |> Enum.map(&Warm.physical/1) ==
             [root, Path.join(root, "packages/hooks/lib/hooks.ex"), root]

    refute "Elixir.Still.beam" in changed(wt, main)
    still = Path.join(wt, "_build/test/lib/prod/ebin/Elixir.Still.beam")
    assert {:ok, info} = Gatehouse.CodePath.compile_info(still)
    assert to_string(info[:source]) == Path.join(root, "lib/still.ex")
  end

  test "a lane from a build whose modules name a third checkout names its own sources",
       %{tmp_dir: dir} do
    main = checkout(dir)
    ebin = "_build/test/lib/prod/ebin"
    own = compiled_from(main, "#{ebin}/Elixir.Still.beam", "/gone/lib/still.ex")
    made = compiled_from(main, "#{ebin}/Elixir.Prod.beam", "/gone/deps/hooks/lib/hooks.ex")
    wt = Path.join(dir, "wt/third")
    assert {:ok, ^wt} = LaneNew.create(main, "third", base: "local", dir: wt, no_ready: true)

    for {{beam, binary}, source} <- [{own, "lib/still.ex"}, {made, "deps/hooks/lib/hooks.ex"}] do
      assert {:ok, info} = Gatehouse.CodePath.compile_info(Path.join(wt, beam))
      assert to_string(info[:source]) == Path.join(Warm.physical(wt), source)
      assert Gatehouse.CodePath.md5(Path.join(wt, beam)) == {:ok, :beam_lib.md5(binary) |> md5()}
      assert File.read!(Path.join(main, beam)) == binary
    end
  end

  defp md5({:ok, {_module, md5}}), do: md5

  defp compiled_from(root, beam, source) do
    path = Path.join(root, beam)
    {:ok, _module, chunks} = :beam_lib.all_chunks(String.to_charlist(path))
    info = :erlang.term_to_binary(source: String.to_charlist(source))

    {:ok, binary} =
      :beam_lib.build_module(List.keyreplace(chunks, ~c"CInf", 0, {~c"CInf", info}))

    File.write!(path, binary)
    {beam, binary}
  end
end
