defmodule Ops.ConsumerGuardsTest do
  @moduledoc """
  A guard a product runs over Lagrange has a platform-side check
  (`testing/FR-1075`): the rows of `ops/consumer_guards.exs` each name a
  test file or a gate step, and the canary names a failing product test that
  reads Lagrange's tree with no row.
  """
  use ExUnit.Case, async: true
  # protects: a product's guard over Lagrange never stays the only place a problem is found

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @root Path.expand("../..", __DIR__)

  defp steps, do: Enum.map(Ops.Gates.list(:prepush), & &1.name)

  @tag subject: "Ops.ConsumerGuards/rows-name-checks"
  test "every row of ops/consumer_guards.exs names a test file or a gate step" do
    rows = Ops.ConsumerGuards.rows(@root)

    assert Enum.any?(rows, &(&1[:guard] == "service_pin"))
    assert Ops.ConsumerGuards.problems(rows, @root, steps()) == []
  end

  @tag scenario: "testing/FR-1075/S1"
  test "a row with no platform check", %{tmp_dir: dir} do
    rows = [
      [product: :shop, guard: "service_pin", check: {:test, "ops/test/gone_test.exs"}],
      [product: :reelsberry, guard: "routes", check: {:step, "no such step"}],
      [product: :reelsberry, guard: "assets"],
      [product: :shop, guard: "kept", check: {:test, "kept_test.exs"}]
    ]

    File.write!(Path.join(dir, "kept_test.exs"), "")

    assert [missing, step, none] = Ops.ConsumerGuards.problems(rows, dir, ["format"])
    assert missing =~ "shop service_pin"
    assert missing =~ "ops/test/gone_test.exs"
    assert step =~ "reelsberry routes"
    assert step =~ "no such step"
    assert none =~ "reelsberry assets: its check names no gate step and no test file"
  end

  @mix """
  defmodule Fixture.MixProject do
    use Mix.Project

    def project,
      do: [app: :fixture, version: "0.0.0", aliases: [precommit: ["compile"], test: &test/1]]

    defp test(_args) do
      IO.puts(\"""
        1) test pins (Fixture.GuardedTest)
           test/guarded_test.exs:4

        2) test pins (Fixture.UnguardedTest)
           test/unguarded_test.exs:4

        3) test adds (Fixture.PlainTest)
           test/plain_test.exs:4
      \""")

      Mix.raise("3 tests, 3 failures")
    end
  end
  """

  defp repo(dir, files) do
    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), text)
    end

    for args <- [
          ["init", "--quiet", "--initial-branch=main"],
          ["add", "-A"],
          ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "--quiet", "-m", "fixture"]
        ],
        do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
  end

  @tag timeout: 120_000
  @tag scenario: "testing/FR-1075/S2"
  test "an unmirrored guard fails in the canary", %{tmp_dir: tmp} do
    reads = ~s|File.read!(Path.join(Lagrange.Product.framework_root(), "services.env"))\n|

    repo(Path.join(tmp, "product"), %{
      "mix.exs" => @mix,
      ".gitignore" => "/_build/\n",
      "test/guarded_test.exs" => reads,
      "test/unguarded_test.exs" => ~s|File.read!("deps/lagrange/services.env")\n|,
      "test/plain_test.exs" => "1 + 1\n"
    })

    lagrange = Path.join(tmp, "lagrange")

    rows = [
      [
        product: :fixture,
        guard: "guarded",
        test: "test/guarded_test.exs",
        check: {:test, "ops/test/x_test.exs"}
      ]
    ]

    repo(lagrange, %{
      "ops/canary.exs" => inspect(%{fixture: [git: Path.join(tmp, "product"), ref: "main"]}),
      "ops/consumer_guards.exs" => inspect(rows),
      ".gitignore" => "/tmp/\n"
    })

    [result] =
      Ops.Canary.run(Ops.Canary.products(lagrange), lagrange, Path.join(lagrange, "tmp/canary"))

    line = Ops.Canary.line(result)
    assert line =~ "fail fixture test"
    assert line =~ "unmirrored guard: test/unguarded_test.exs"
    refute line =~ "unmirrored guard: test/guarded_test.exs"
    refute line =~ "unmirrored guard: test/plain_test.exs"
  end
end
