defmodule Gatehouse.StaticCheckTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture, StaticCheck, Steps}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @never_compiled "property(for x <- items, do: %{}, x)\n"

  setup %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{
      "lib/a.ex" => "defmodule A do\nend\n",
      "test/fixtures/never_compiled.exs" => @never_compiled,
      "notes.txt" => "f(\n"
    })

    {:ok, dir: dir}
  end

  @tag scenario: "gates/FR-1993/S1"
  test "a tracked fixture no compile reaches is named when it does not parse", %{dir: dir} do
    assert [{"test/fixtures/never_compiled.exs", why}] = StaticCheck.unparsed(dir)
    assert why =~ "line 1"
  end

  @tag scenario: "gates/FR-1993/S2"
  test "the precommit format step refuses an unparseable tracked file", %{dir: dir} do
    error =
      assert_raise Mix.Error, fn ->
        Config.with_scoped(:root, dir, fn -> Steps.step(:format).run.([]) end)
      end

    assert error.message =~ "test/fixtures/never_compiled.exs"
  end

  test "a project outside a git checkout has no tracked file to refuse", %{dir: dir} do
    File.rm_rf!(Path.join(dir, ".git"))
    assert StaticCheck.parse!(dir) == :ok
  end

  test "two migrations of one version, each fine alone, are both named", %{dir: dir} do
    for file <- ~w(one/migrations/20261224212000_a one/migrations/20261224212000_b
                   two/migrations/20261224212000_c one/migrations/20261224213000_d) do
      path = Path.join(dir, "priv/#{file}.exs")
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, ":ok\n")
    end

    GitFixture.git!(dir, ["add", "priv"])

    assert [_unparsed, {a, why}, {b, _}] = StaticCheck.unparsed(dir)

    assert {Path.basename(a), Path.basename(b)} ==
             {"20261224212000_a.exs", "20261224212000_b.exs"}

    assert why =~ b
  end

  test "the steps a product names for its hand-back follow the static ones, each once" do
    assert StaticCheck.steps(~w(credo compile test), ~w(ash.codegen compile)) ==
             ~w(compile credo ash.codegen)

    assert StaticCheck.steps(~w(credo)) == ~w(credo)
  end

  test "an untracked file is not judged", %{dir: dir} do
    File.write!(Path.join(dir, "lib/draft.ex"), "defmodule Draft do\n")
    assert [{"test/fixtures/never_compiled.exs", _}] = StaticCheck.unparsed(dir)
  end

  test "steps the host stopped or had no room for are lost, not red", %{dir: dir} do
    GitFixture.git!(dir, ["rm", "-q", "-f", "test/fixtures/never_compiled.exs"])
    File.write!(Path.join(dir, "mix.exs"), "%{}")

    run = fn status ->
      StaticCheck.run(dir, [], fn
        "git", args, opts -> System.cmd("git", args, opts)
        _mix, ["gatehouse.static"], _opts -> {"out", status}
      end)
    end

    assert run.(0) == :ok
    assert run.(1) == {:error, "out"}
    for status <- [75, 124, 137, 143], do: assert(run.(status) == {:lost, "out"})
  end
end
