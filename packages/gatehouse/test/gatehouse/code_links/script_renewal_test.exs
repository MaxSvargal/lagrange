defmodule Gatehouse.CodeLinks.ScriptRenewalTest do
  # protects: testing/FR-12278, an expired record widens a selection until every test runs again
  use ExUnit.Case, async: true

  alias Gatehouse.CodeLinks
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @one "test/one_test.exs"
  @two "test/two_test.exs"
  @start 50
  @fixture "test/support/fixture.exs"

  @project %{
    ".gitignore" => "_build/\nloads\nruns\n",
    ".gatehouse.exs" => """
    [
      tests: [
        sources: ["lib/**/*.ex", "test/support/**/*.exs"],
        tests: ["test/**/*_test.exs"],
        store: "fx-test-passes"
      ]
    ]
    """,
    "mix.exs" => """
    defmodule Scratch.MixProject do
      use Mix.Project
      def project, do: [app: :scratch, version: "0.1.0", deps: []]
    end
    """,
    "lib/a.ex" => """
    defmodule A do
      def one, do: 1
      def two, do: 1
    end
    """,
    "lib/kept.ex" => "defmodule Kept do\n  def run, do: :ok\nend\n",
    "test/test_helper.exs" => """
    Code.require_file("support/fixture.exs", __DIR__)
    File.write!("runs", "helper", [:append])
    ExUnit.start()
    """,
    @fixture => """
    defmodule Fixture do
      require Gen
      def value, do: Gen.value()
    end
    """
  }

  @load """
  {:ok, _} = Application.ensure_all_started(:ex_unit)
  Application.put_env(:ex_unit, :autorun, false)
  Enum.each(System.argv(), &Code.require_file/1)
  """

  # `files:` test files, of which the first calls `A.one` and the rest `A.two`.
  setup %{tmp_dir: root} = context do
    more =
      for n <- 3..(context[:files] || @start), do: {"test/t#{n}_test.exs", test_file("T#{n}")}

    tests = Map.new([{@one, test_file("One")}, {@two, test_file("Two")} | more])
    GitFixture.repo!(root, @project |> Map.merge(tests) |> Map.put("lib/gen.ex", gen(1)))
    loads = [@fixture | Map.keys(tests)]
    command = ["mix", "run", "--no-start", "-e", @load | loads]
    assert {_out, 0} = CodeLinks.compile(command, root: root, cd: root, env: env(), loads: loads)
    File.rm!(Path.join(root, "loads"))
    %{tests: Enum.sort(Map.keys(tests))}
  end

  defp env, do: Gatehouse.Tests.ChildEnv.env([{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", nil}])

  defp gen(value, more \\ "nil") do
    """
    defmodule Gen do
      defmacro value, do: #{value}
      def load(name), do: name && #{more}
    end
    """
  end

  defp test_file(name) do
    """
    defmodule #{name}Test do
      use ExUnit.Case
      require Gen
      File.write!("loads", "#{name}\\n", [:append])
      Gen.load("#{name}")

      test "a" do
        File.write!("runs", "#{name}", [:append])
        assert A.#{if name == "One", do: "one", else: "two"}() + Fixture.value() == Gen.value() + 1
      end
    end
    """
  end

  defp loads(root) do
    case File.read(Path.join(root, "loads")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.sort()
      {:error, :enoent} -> []
    end
  end

  defp unrecorded(root) do
    bare = Closure.build(root, mode: :node, ports: %{}).links.unrecorded
    Enum.sort(Enum.reject(bare, &(&1 in ["mix.exs", "test/test_helper.exs"])))
  end

  @select """
  Mix.start()
  root = File.cwd!()
  Gatehouse.Tests.Affected.select(root, ~w(--since HEAD --explain --dry-run), shared: nil)
  """

  # What a selection by function prints, as its own VM: the loads it tells of and the tests.
  defp selected(root) do
    ebin = Path.dirname(to_string(:code.which(CodeLinks)))

    {out, 0} =
      System.cmd("elixir", ["-pa", ebin, "-e", @select],
        cd: root,
        env: Gatehouse.Tests.ChildEnv.env([{"GATEHOUSE_CLOSURE", "node"}]),
        stderr_to_stdout: true
      )

    lines = String.split(out, "\n", trim: true)

    %{
      said: Enum.filter(lines, &(&1 =~ ~r/^loading|^code links: /)),
      tests: for("  test/" <> _ = line <- lines, do: String.trim(line))
    }
  end

  defp change_one!(root) do
    path = Path.join(root, "lib/a.ex")
    File.write!(path, String.replace(File.read!(path), "one, do: 1", "one, do: 22"))
  end

  @tag scenario: "testing/FR-12278/S1"
  test "a changed macro selects by function again after one load, and no test runs", ctx do
    GitFixture.put!(ctx.tmp_dir, "lib/gen.ex", gen(22))
    GitFixture.commit!(ctx.tmp_dir, "the macro")
    assert unrecorded(ctx.tmp_dir) == Enum.sort([@fixture | ctx.tests] ++ ["lib/gen.ex"])
    change_one!(ctx.tmp_dir)

    assert %{said: ["loading 50 test files" <> _], tests: [@one <> "  <- lib/a.ex: A.one"]} =
             selected(ctx.tmp_dir)

    assert length(loads(ctx.tmp_dir)) == @start
    assert unrecorded(ctx.tmp_dir) == []
    refute File.exists?(Path.join(ctx.tmp_dir, "runs"))
  end

  @tag scenario: "testing/FR-12278/S2"
  test "a test file that does not load is named, and costs no other its record", ctx do
    GitFixture.put!(ctx.tmp_dir, "lib/gen.ex", gen(1, ~s|name == "Two" && raise("off")|))
    GitFixture.commit!(ctx.tmp_dir, "the macro")
    change_one!(ctx.tmp_dir)

    assert %{said: ["loading 50" <> _, named], tests: [one, two]} = selected(ctx.tmp_dir)
    assert named == "code links: #{@two} does not load: ** (RuntimeError) off"
    assert one == @one <> "  <- lib/a.ex: A.one"
    assert @two <> "  <- lib/a.ex" <> _ = two
    assert unrecorded(ctx.tmp_dir) == [@two]

    assert %{said: [], tests: [^one, ^two]} = selected(ctx.tmp_dir)
    assert length(loads(ctx.tmp_dir)) == @start
  end

  @tag scenario: "testing/FR-12278/S3"
  @tag files: @start - 1
  test "fewer test files than a load pays for run as they are", ctx do
    GitFixture.put!(ctx.tmp_dir, "lib/gen.ex", gen(22))
    GitFixture.commit!(ctx.tmp_dir, "the macro")
    change_one!(ctx.tmp_dir)

    assert %{said: [], tests: tests} = selected(ctx.tmp_dir)
    assert length(tests) == @start - 1
    assert loads(ctx.tmp_dir) == []
  end

  @tag scenario: "testing/FR-12278/S4"
  test "a change that selects every recorded test file loads none", ctx do
    kept = "test/kept_test.exs"

    GitFixture.put!(ctx.tmp_dir, kept, """
    defmodule KeptTest do
      use ExUnit.Case
      test "a", do: assert(A.one())
    end
    """)

    given = [root: ctx.tmp_dir, cd: ctx.tmp_dir, env: env(), loads: [kept]]
    command = ["mix", "run", "--no-start", "-e", @load, kept]
    assert {_out, 0} = CodeLinks.compile(command, given)
    GitFixture.put!(ctx.tmp_dir, "lib/gen.ex", gen(22))
    GitFixture.commit!(ctx.tmp_dir, "the macro and a test")
    refute kept in unrecorded(ctx.tmp_dir)
    change_one!(ctx.tmp_dir)

    assert %{said: [], tests: tests} = selected(ctx.tmp_dir)
    assert length(tests) == @start + 1
    assert loads(ctx.tmp_dir) == []
  end

  @tag scenario: "testing/FR-12278/S5"
  test "a pass stays when its run gave the test file its record", ctx do
    GitFixture.put!(ctx.tmp_dir, "lib/gen.ex", gen(22))
    GitFixture.commit!(ctx.tmp_dir, "the macro")
    opts = [mode: :node, ports: %{}]
    before = Closure.build(ctx.tmp_dir, opts)
    store = Store.default(ctx.tmp_dir)
    key = before |> Closure.keys_in([@one]) |> Map.fetch!(@one)
    Store.record(store, key)

    loads = [@fixture, @one]
    command = ["mix", "run", "--no-start", "-e", @load | loads]
    given = [root: ctx.tmp_dir, cd: ctx.tmp_dir, env: env(), loads: loads]
    assert {_out, 0} = CodeLinks.compile(command, given)
    refute @one in unrecorded(ctx.tmp_dir)

    assert Affected.moved(before, store, 0, opts) == []
    assert Store.passed?(store, key)
  end
end
