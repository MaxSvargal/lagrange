defmodule Gatehouse.HandbackQuickTest do
  @moduledoc """
  `mix gatehouse.handback --quick` (`gates/FR-2003`), a lane's one check of its own files. S1 to S3
  start the real child in a scratch product; the others give its output through the `cmd:` seam.
  """
  use ExUnit.Case, async: true

  # protects: gates/FR-2003, Gatehouse.Handback.Quick

  alias Gatehouse.{GitFixture, Handback.Quick}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Section do
    @moduledoc "An extension whose ticked tasks name the files of `named.txt`."
    def task_tests(root, _base),
      do: root |> Path.join("named.txt") |> File.read!() |> String.split("\n", trim: true)
  end

  setup %{tmp_dir: dir} do
    n = System.unique_integer([:positive])

    GitFixture.repo!(dir, %{
      ".gitignore" => "_build/\n",
      ".formatter.exs" => ~s([inputs: ["lib/**/*.ex"]]\n),
      ".gatehouse.exs" =>
        inspect(
          base: "main",
          extensions: [Section],
          gates: [precommit: [:compile, :format, :readonly]]
        ),
      "mix.exs" => """
      defmodule QuickFixture#{n}.MixProject do
        use Mix.Project
        def project, do: [app: :quick#{n}, version: "0.1.0"]
      end
      """,
      "named.txt" => "",
      "test/a_test.exs" => "",
      "lib/old.ex" => "defmodule Old do\n  @moduledoc false\n  def  go, do: 1\nend\n"
    })

    GitFixture.git!(dir, ["checkout", "-q", "-b", "lane/x"])
    {:ok, dir: dir}
  end

  # The scratch product has no deps: its `mix` gets this VM's code path.
  defp real(dir) do
    erl = "-pa " <> Enum.map_join(:code.get_path(), " ", &to_string/1)

    Quick.run(dir,
      cmd: fn [mix | args], dir, env ->
        env = [{"ELIXIR_ERL_OPTIONS", erl}, {"MIX_ENV", "test"} | env]
        System.cmd(mix, args, cd: dir, env: env, stderr_to_stdout: true)
      end
    )
  end

  # The child prints `rows` and `text`; the test run prints `tests`.
  defp given(dir, rows, text \\ "", opts \\ []) do
    test = self()
    rows = for {name, status, why} <- rows, do: %{quick: name, status: status, message: why}
    out = Enum.map_join(rows ++ [%{quick: "left", steps: ["readonly"]}], "\n", &JSON.encode!/1)

    Quick.run(dir,
      tests: opts[:tests] != nil,
      cmd: fn argv, _dir, _env ->
        send(test, {:ran, argv})
        if "gatehouse.static" in argv, do: {text <> "\n" <> out, 0}, else: opts[:tests]
      end
    )
  end

  @tag scenario: "gates/FR-2003/S1"
  test "gates/FR-2003/S1 a warning of a changed file is one line with its place", %{dir: dir} do
    GitFixture.put!(
      dir,
      "lib/new.ex",
      "defmodule New do\n  @moduledoc false\n  def go(x), do: 1\nend\n"
    )

    assert {1, ["lib/new.ex:3: compile: variable \"x\" is unused" <> _ | rest]} = real(dir)
    assert Enum.all?(rest, &(&1 =~ "compile did not pass"))
  end

  @tag scenario: "gates/FR-2003/S2"
  test "gates/FR-2003/S2 only the files the lane changed are judged", %{dir: dir} do
    GitFixture.put!(
      dir,
      "lib/new.ex",
      "defmodule New do\n  @moduledoc false\n  def go, do: 1\nend\n"
    )

    assert {0, [ok, left]} = real(dir)
    assert ok =~ "hand-back: quick ok, 1 files changed since main: "
    for step <- ~w(compile format), do: assert(ok =~ step)
    assert left == "left to the train: tests, readonly, dead_paths, credo (not in this project)"

    GitFixture.put!(
      dir,
      "lib/new.ex",
      "defmodule New do\n  @moduledoc false\n  def  go, do: 1\nend\n"
    )

    assert {1, ["lib/new.ex: format" <> _]} = real(dir)
  end

  @tag scenario: "gates/FR-2003/S3"
  test "gates/FR-2003/S3 a check that could not run is no pass", %{dir: dir} do
    settings = ~s([base: "main", handback: [quick: ["gone"]], gates: [precommit: [:compile]]]\n)
    GitFixture.put!(dir, ".gatehouse.exs", settings)
    assert {75, ["not checked: gone: no gate of .gatehouse.exs declares this step"]} = real(dir)

    assert {75, ["not checked: migrations: no database"]} =
             given(dir, [{"compile", "ok", ""}, {"migrations", "environment", "no database"}])

    assert {75, ["not checked: the steps after it: the run ended with 137: killed"]} =
             Quick.run(dir, cmd: fn _, _, _ -> {"killed\n", 137} end)
  end

  test "a lane with no base to diff against is not checked", %{dir: dir} do
    GitFixture.git!(dir, ["checkout", "-q", "main"])

    assert {75, ["not checked: every step: no diff" <> _]} =
             Quick.run(dir, cmd: fn _, _, _ -> flunk("a child ran") end)
  end

  @tag scenario: "gates/FR-2003/S4"
  test "gates/FR-2003/S4 a finding in a file the lane left alone is named and does not fail", %{
    dir: dir
  } do
    GitFixture.put!(dir, "lib/new.ex", "")
    rows = [{"compile", "ok", ""}, {"source_rules", "failed", "source_rules: 2 findings"}]

    assert {0,
            [
              "red in a file this lane did not change: lib/old.ex:3: source_rules: no such call"
              | _
            ]} =
             given(dir, rows, "[source_rules]   lib/old.ex:3: no such call")

    assert {1, ["lib/new.ex:1: source_rules: no such call"]} =
             given(
               dir,
               rows,
               "[source_rules]   lib/old.ex:3: no such call\n[source_rules]   lib/new.ex:1: no such call"
             )
  end

  test "a line of Credo keeps its place and message, and no other line is printed", %{dir: dir} do
    GitFixture.put!(dir, "lib/new.ex", "")
    rows = [{"compile", "ok", ""}, {"credo", "failed", "mix credo exited 4"}]
    text = "Checking 1 file\n[credo] #{dir}/lib/new.ex:3:5: R: Modules need a doc.\n[credo] done"
    assert {1, ["lib/new.ex:3: credo: R: Modules need a doc."]} = given(dir, rows, text)
  end

  describe "--tests" do
    setup %{dir: dir} do
      GitFixture.put!(dir, "named.txt", "test/a_test.exs\n")
    end

    @tag scenario: "gates/FR-2003/S5"
    test "gates/FR-2003/S5 the files the ticked tasks name run once, together", %{dir: dir} do
      GitFixture.put!(dir, "test/b_test.exs", "")
      GitFixture.put!(dir, "named.txt", "test/a_test.exs\ntest/b_test.exs\n")
      green = {"2 of 9 test files selected\n", 0}

      assert {0, [ok, "left to the train: readonly"]} =
               given(dir, [{"compile", "ok", ""}], "", tests: green)

      assert ok =~ "compile, 2 test files"

      assert_received {:ran, ["mix", "gatehouse.static", "--changed"]}

      assert_received {:ran,
                       ["mix", "gatehouse.affected", "--files", "test/a_test.exs,test/b_test.exs"]}

      refute_received {:ran, _}

      red =
        {"2 of 9 test files selected\n\n  1) test adds up (ATest)\n     test/a_test.exs:7\n     nope\n",
         2}

      assert {1, ["test/a_test.exs:7: test adds up"]} =
               given(dir, [{"compile", "ok", ""}], "", tests: red)
    end

    @tag scenario: "gates/FR-2003/S6"
    test "gates/FR-2003/S6 a test file that did not run is not checked", %{dir: dir} do
      ok = [{"compile", "ok", ""}]
      none = {"0 of 9 test files selected\n", 0}
      assert {75, ["not checked: tests: not every file" <> _]} = given(dir, ok, "", tests: none)

      assert {75, ["not checked: tests: the run ended with 137"]} =
               given(dir, ok, "", tests: {"", 137})

      GitFixture.put!(dir, "named.txt", "test/gone_test.exs\n")

      assert {75, ["not checked: tests: no single file is test/gone_test.exs"]} =
               given(dir, ok, "", tests: none)

      GitFixture.put!(dir, "named.txt", "")

      assert {75, ["not checked: tests: no task this lane ticked" <> _]} =
               given(dir, ok, "", tests: none)
    end
  end
end
