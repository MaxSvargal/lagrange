defmodule Gatehouse.PackageSurface.ApiTest do
  @moduledoc """
  `platform/FR-061/S1` -- an added function only needs the snapshot rewritten.
  `platform/FR-061/S2` -- a removed function needs a Breaking entry.
  `platform/FR-061/S3` -- a DSL option rename is a break.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface.Api

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp snapshot!(root), do: write(root, "api.snapshot", Api.render(root))

  defp rows!(root), do: Api.rows(root)

  defp covered!(root, rows),
    do:
      write(root, "lib/mix/tasks/pkg.upgrade.ex", """
      defmodule Mix.Tasks.Pkg.Upgrade do
        @moduledoc "Upgrades."
        def steps, do: [{"abc123", &Function.identity/1, covers: #{inspect(rows)}}]
      end
      """)

  defp runner(funs) do
    """
    defmodule Pkg.Runner do
      @moduledoc "Runs."
      @moduledoc tier: :public
    #{funs}
    end

    defmodule Pkg.Helper do
      @moduledoc "Helps."
      @moduledoc tier: :internal
      def help, do: :ok
    end
    """
  end

  defp dsl(option) do
    """
    defmodule Pkg.Dsl do
      @moduledoc "The DSL."
      @moduledoc tier: :extension
      @step %Spark.Dsl.Entity{name: :step, target: Pkg.Step, schema: [#{option}: [type: :integer]]}
      @steps %Spark.Dsl.Section{name: :steps, entities: [@step]}
      use Spark.Dsl.Extension, sections: [@steps]

      @callback handle(term()) :: term()
    end
    """
  end

  @tag scenario: "platform/FR-061/S1"
  test "an added function only needs the snapshot rewritten", %{tmp_dir: root} do
    write(root, "lib/pkg/runner.ex", runner("  def run(a), do: a"))
    snapshot!(root)
    previous = rows!(root)

    assert "fun Pkg.Runner.run/1" in previous
    refute Enum.any?(previous, &String.contains?(&1, "Pkg.Helper"))

    write(root, "lib/pkg/runner.ex", runner("  def run(a), do: a\n  def run(a, b), do: {a, b}"))
    assert [stale] = Api.problems(root, previous)
    assert stale =~ "+fun Pkg.Runner.run/2"
    assert stale =~ "mix gatehouse.api --write"

    snapshot!(root)
    assert Api.problems(root, previous) == []
  end

  @tag scenario: "platform/FR-061/S1"
  test "a callback of a module defined inside an `if` block is a row", %{tmp_dir: root} do
    write(root, "lib/pkg/kit.ex", """
    if Mix.env() == :test do
      defmodule Pkg.Kit do
        @moduledoc "A kit."
        @moduledoc tier: :extension
        @callback scope() :: term()
      end
    end
    """)

    assert "callback Pkg.Kit.scope/0" in rows!(root)
  end

  @tag scenario: "platform/FR-061/S2"
  test "a removed function needs a Breaking entry naming it", %{tmp_dir: root} do
    write(root, "lib/pkg/runner.ex", runner("  def run(a), do: a\n  def stop, do: :ok"))
    snapshot!(root)
    previous = rows!(root)

    write(root, "lib/pkg/runner.ex", runner("  def stop, do: :ok"))
    covered!(root, ["fun Pkg.Runner.run/1"])
    snapshot!(root)

    write(
      root,
      "CHANGELOG.md",
      "# Changelog\n\n## 0.2.0\n\n- Faster.\n\n## 0.1.0\n\n### Breaking\n\n- `run/1`\n"
    )

    assert [unnamed] = Api.problems(root, previous)
    assert unnamed =~ "run/1"
    assert unnamed =~ "CHANGELOG.md"

    write(
      root,
      "CHANGELOG.md",
      "# Changelog\n\n## 0.2.0\n\n### Breaking\n\n- `Pkg.Runner.run/1` is gone; call `stop/0`.\n\n### Added\n\n- Nothing.\n"
    )

    assert Api.problems(root, previous) == []
  end

  @tag scenario: "platform/FR-061/S3"
  test "a DSL option rename is one removed and one added row, and a break", %{tmp_dir: root} do
    write(root, "lib/pkg/dsl.ex", dsl("retries"))
    snapshot!(root)
    previous = rows!(root)

    assert "dsl Pkg.Dsl section steps" in previous
    assert "dsl Pkg.Dsl entity steps.step" in previous
    assert "callback Pkg.Dsl.handle/1" in previous

    write(root, "lib/pkg/dsl.ex", dsl("attempts"))
    covered!(root, ["dsl Pkg.Dsl option steps.step.retries"])
    snapshot!(root)

    assert rows!(root) -- previous == ["dsl Pkg.Dsl option steps.step.attempts"]
    assert previous -- rows!(root) == ["dsl Pkg.Dsl option steps.step.retries"]
    assert [unnamed] = Api.problems(root, previous)
    assert unnamed =~ "retries"

    write(root, "CHANGELOG.md", "## 0.2.0\n\n### Breaking\n\n- `retries` is now `attempts`.\n")
    assert Api.problems(root, previous) == []
  end

  @tag subject: "platform/FR-061/a-row-another-package-now-holds-has-moved"
  test "a row another package now holds has moved and needs no Breaking entry", %{tmp_dir: root} do
    from = Path.join(root, "packages/from")
    to = Path.join(root, "packages/to")
    write(from, "lib/pkg/runner.ex", runner("  def run(a), do: a"))
    snapshot!(from)
    previous = rows!(from)

    File.rm!(Path.join(from, "lib/pkg/runner.ex"))
    snapshot!(from)
    assert [_module, _fun, _module_early, _fun_early] = Api.problems(from, previous)

    write(to, "lib/pkg/runner.ex", runner("  def run(a), do: a"))
    snapshot!(to)
    assert Api.problems(from, previous) == []
  end

  @tag subject: "platform/FR-088/one-dated-glob-covers-the-flip"
  test "one `<package>/*` entry naming the flip covers every dropped row until its date",
       %{tmp_dir: root} do
    pkg = Path.join(root, "packages/pkg")
    write(pkg, "lib/pkg/runner.ex", runner("  def run(a), do: a\n  def stop, do: :ok"))
    snapshot!(pkg)
    previous = rows!(pkg)

    File.rm!(Path.join(pkg, "lib/pkg/runner.ex"))
    covered!(pkg, previous)
    snapshot!(pkg)

    glob =
      "## Unreleased\n\n### Breaking\n\n- `pkg/*`: untagged is internal (`state-the-public-surface`).\n"

    write(pkg, "CHANGELOG.md", glob)
    assert Api.problems(pkg, previous, :api, ~D[2026-12-05]) == []
    assert [_, _, _] = Api.problems(pkg, previous, :api, ~D[2026-12-06])

    write(pkg, "CHANGELOG.md", String.replace(glob, "`pkg/*`", "`other/*`"))
    assert [_, _, _] = Api.problems(pkg, previous, :api, ~D[2026-11-05])

    write(pkg, "CHANGELOG.md", String.replace(glob, " (`state-the-public-surface`)", ""))
    assert [_, _, _] = Api.problems(pkg, previous, :api, ~D[2026-11-05])
  end
end
