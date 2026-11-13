defmodule Gatehouse.Tests.FlakeEventsTest do
  # protects: every observed flake is one `flake` or `step_flake` event and recording never changes an outcome (testing/FR-1083)
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Events

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @flip """
  defmodule FlipTest do
    use ExUnit.Case

    test "passes once, then fails" do
      flag = Path.expand("../flag", __DIR__)
      seen? = File.exists?(flag)
      File.write!(flag, "")
      refute seen?
    end
  end
  """

  @helper """
  for path <- String.split(System.get_env("GATEHOUSE_PATHS", ""), ":", trim: true),
      do: Code.prepend_path(path)

  ExUnit.start(formatters: [ExUnit.CLIFormatter, Gatehouse.Tests.Recorder])
  """

  # A fixture app in git whose one test passes on its first run and
  # fails on every later one, by a flag file the test itself writes.
  defp app!(dir) do
    File.mkdir_p!(dir)

    repo!(dir, %{
      ".gitignore" => "_build/\nflag\nrun/\npasses/\n",
      "mix.exs" => """
      defmodule Flip.MixProject do
        use Mix.Project
        def project, do: [app: :flip, version: "0.1.0", deps: []]
      end
      """,
      "test/test_helper.exs" => @helper,
      "test/flip_test.exs" => @flip
    })

    dir
  end

  # Runs the fixture's suite under the recorder with `key` as the test
  # file's closure key, as `mix gatehouse.affected` would hand it over.
  defp run(dir, key) do
    run = Path.join([dir, "run", "#{key}.etf"])
    File.mkdir_p!(Path.dirname(run))

    File.write!(
      run,
      :erlang.term_to_binary(%{
        root: dir,
        store: Path.join(dir, "passes"),
        misses: Path.join(dir, "run/misses"),
        keys: %{Path.join(dir, "test/flip_test.exs") => key}
      })
    )

    ebin = Path.dirname(to_string(:code.which(Gatehouse.Tests.Recorder)))

    env = [
      {"MIX_ENV", "test"},
      {"GATEHOUSE_TEST_PASSES", run},
      {"GATEHOUSE_PATHS", ebin},
      {"MIX_BUILD_PATH", nil},
      {"MIX_DEPS_PATH", nil}
    ]

    {_out, status} = System.cmd("mix", ["test"], cd: dir, env: env, stderr_to_stdout: true)
    status
  end

  defp flakes(dir), do: Events.read(dir, with_test: true, kind: "flake")

  defp name_hash(name),
    do: :crypto.hash(:sha256, name) |> Base.encode16(case: :lower) |> binary_part(0, 12)

  @tag subject: "testing/FR-1083/S1"
  test "a flip under one key", %{tmp_dir: tmp} do
    same = app!(Path.join(tmp, "same"))
    key = String.duplicate("a", 64)

    assert run(same, key) == 0
    assert run(same, key) != 0

    assert [%{"source" => "recorder", "data" => data}] = flakes(same)

    assert data == %{
             "test" => "same/test/flip_test.exs:" <> name_hash("test passes once, then fails"),
             "key" => key
           }

    moved = app!(Path.join(tmp, "moved"))

    assert run(moved, key) == 0
    assert run(moved, String.duplicate("b", 64)) != 0
    assert flakes(moved) == []
  end

  @long "test/promoted/a_change_whose_name_is_long/a_scenario_whose_name_is_long_too_test.exs"

  @two """
  defmodule LongTest do
    use ExUnit.Case

    test "a stays" do
      assert true
    end

    test "b flips" do
      flag = Path.expand("../../../flag", __DIR__)
      seen? = File.exists?(flag)
      File.write!(flag, "")
      refute seen?
    end
  end
  """

  @tag subject: "testing/FR-1083/S4"
  test "a long key keeps its event", %{tmp_dir: tmp} do
    dir = app!(Path.join(tmp, "flaky app"))
    File.rm!(Path.join(dir, "test/flip_test.exs"))
    File.mkdir_p!(Path.dirname(Path.join(dir, @long)))
    File.write!(Path.join(dir, @long), @two)
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-qm", "long"])

    file = Path.join(dir, @long)
    assert byte_size("flaky app/#{@long}:" <> name_hash("test b flips")) > 80

    assert run_file(dir, file) == 0
    assert run_file(dir, file) != 0

    assert [%{"source" => "recorder", "data" => %{"test" => key}}] = flakes(dir)
    assert byte_size(key) <= 80
    refute key =~ ~r/\s/u
    assert key == Gatehouse.Tests.Flake.key(dir, file, "test b flips")

    # A test is flaky at two events. Two live ones stand in for later
    # flips, whether or not the recorder marked its own as a test.
    for _ <- 1..2,
        do: :ok = Events.append(dir, "flake", %{"test" => key}, source: "recorder", test: false)

    assert [%{test: ^key}] = Gatehouse.Tests.FlakeRate.main(dir, [])
    assert_received {:mix_shell, :info, ["flake: " <> line]}
    assert line =~ ~s("b flips")
  end

  # `run/2` for a test file other than `test/flip_test.exs`.
  defp run_file(dir, file) do
    key = String.duplicate("c", 64)
    run = Path.join([dir, "run", "#{key}.etf"])
    File.mkdir_p!(Path.dirname(run))

    info = %{
      root: dir,
      store: Path.join(dir, "passes"),
      misses: Path.join(dir, "run/misses"),
      keys: %{file => key}
    }

    File.write!(run, :erlang.term_to_binary(info))
    ebin = Path.dirname(to_string(:code.which(Gatehouse.Tests.Recorder)))

    env = [
      {"MIX_ENV", "test"},
      {"GATEHOUSE_TEST_PASSES", run},
      {"GATEHOUSE_PATHS", ebin},
      {"MIX_BUILD_PATH", nil},
      {"MIX_DEPS_PATH", nil}
    ]

    {_out, status} = System.cmd("mix", ["test"], cd: dir, env: env, stderr_to_stdout: true)
    status
  end
end
