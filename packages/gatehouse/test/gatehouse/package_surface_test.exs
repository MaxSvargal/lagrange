defmodule Gatehouse.PackageSurfaceTest do
  @moduledoc """
  `platform/FR-040/S1` -- an export only its own package calls is reported.
  `platform/FR-040/S2` -- a DSL option no consumer sets is reported.
  `platform/FR-040/S3` -- the check holds a package to its baseline and ceiling.
  `platform/FR-041/S1` -- an evaluator in a package is reported.
  `platform/FR-041/S2` -- a rule held as data is reported.
  `platform/FR-042/S1` -- a read outside the Config module is reported.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface

  @moduletag :tmp_dir

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp package(tmp, files) do
    root = Path.join(tmp, "pkg")
    Enum.each(files, fn {rel, body} -> write(root, rel, body) end)
    root
  end

  defp consumer(tmp, body) do
    root = Path.join(tmp, "app")
    write(root, "lib/app.ex", body)
    [root]
  end

  @exports %{
    "lib/pkg.ex" => """
    defmodule Pkg do
      @behaviour Pkg.Handler
      def used(x), do: x
      def unused, do: :ok
      def internal, do: :ok
      @impl true
      def handle(x), do: x
    end
    """,
    "lib/pkg/user.ex" => """
    defmodule Pkg.User do
      def go, do: Pkg.internal()
    end
    """,
    "test/pkg_test.exs" => """
    defmodule PkgTest do
      def t, do: Pkg.unused()
    end
    """
  }

  @tag subject: "platform/FR-040/unused-2-names-the-exports-no"
  test "unused/2 names the exports no consumer calls", %{tmp_dir: tmp} do
    root = package(tmp, @exports)
    consumers = consumer(tmp, "defmodule App do\n  def go, do: Pkg.used(1)\nend\n")

    unused = PackageSurface.unused(root, consumers)

    assert {Pkg, :internal, 0} in unused
    assert {Pkg, :unused, 0} in unused
    refute Enum.any?(unused, fn {m, f, _} -> m == Pkg and f in [:used, :handle] end)
  end

  @dsl """
  defmodule Pkg.Dsl do
    @step %Spark.Dsl.Entity{
      name: :step,
      target: Pkg.Step,
      schema: [
        retries: [type: :integer],
        backoff: [type: :integer]
      ]
    }
    @steps %Spark.Dsl.Section{name: :steps, entities: [@step]}
    use Spark.Dsl.Extension, sections: [@steps]
  end
  """

  @tag subject: "platform/FR-040/unused-options-2-names-the-options"
  test "unused_options/2 names the options no consumer sets", %{tmp_dir: tmp} do
    root = package(tmp, %{"lib/pkg/dsl.ex" => @dsl})

    consumers =
      consumer(
        tmp,
        "defmodule App.Flow do\n  steps do\n    step :a do\n      retries 3\n    end\n  end\nend\n"
      )

    assert Enum.sort(PackageSurface.options(root)) == [:backoff, :retries]
    assert PackageSurface.unused_options(root, consumers) == [:backoff]
  end

  @tag subject: "platform/FR-040/check-2-passes-within-the-baseline"
  test "check/2 passes within the baseline and reports outside it", %{tmp_dir: tmp} do
    root =
      package(tmp, %{
        "lib/pkg.ex" => "defmodule Pkg do\n  def used, do: :ok\n  def spare, do: :ok\nend\n",
        "lib/pkg/dsl.ex" => @dsl,
        "surface.baseline" => "unused Pkg.spare/0\noption backoff\n",
        "options.ceiling" => "options 2\n"
      })

    consumers =
      consumer(tmp, "defmodule App do\n  def go, do: Pkg.used()\n  def f, do: (retries 3)\nend\n")

    assert PackageSurface.check(root, consumers) == :ok

    write(root, "lib/pkg/extra.ex", "defmodule Pkg.Extra do\n  def lonely, do: :ok\nend\n")
    assert reported(fn -> PackageSurface.check(root, consumers) end) =~ "Pkg.Extra.lonely/0"

    File.rm!(Path.join(root, "lib/pkg/extra.ex"))
    write(root, "options.ceiling", "options 1\n")
    assert reported(fn -> PackageSurface.check(root, consumers) end) =~ "options.ceiling"
  end

  defp reported(fun) do
    assert fun.() == :ok
    assert_received {:mix_shell, :info, [report]}
    report
  end

  @tag subject: "platform/FR-041/logic-as-data-1-names-evaluator"
  test "logic_as_data/1 names evaluator calls and not parsing", %{tmp_dir: tmp} do
    root =
      package(tmp, %{
        "lib/pkg/eval.ex" =>
          "defmodule Pkg.Eval do\n  def run(s), do: Code.eval_string(s)\nend\n",
        "lib/pkg/parse.ex" =>
          "defmodule Pkg.Parse do\n  def run(s), do: Code.string_to_quoted!(s)\nend\n"
      })

    found = PackageSurface.logic_as_data(root)

    assert Enum.any?(found, fn {file, _line, form} ->
             file == "lib/pkg/eval.ex" and form =~ "Code.eval_string"
           end)

    refute Enum.any?(found, fn {file, _, _} -> file == "lib/pkg/parse.ex" end)
  end

  @tag subject: "platform/FR-041/logic-as-data-1-names-rules"
  test "logic_as_data/1 names rules held as data and not plain fields", %{tmp_dir: tmp} do
    root =
      package(tmp, %{
        "lib/pkg/policy.ex" => """
        defmodule Pkg.Policy do
          use Ash.Resource

          attributes do
            attribute :rules, :map
            attribute :name, :string
          end
        end
        """,
        "lib/pkg/dsl.ex" => """
        defmodule Pkg.Dsl do
          @gate %Spark.Dsl.Entity{name: :gate, target: Pkg.Gate, schema: [condition: [type: :string]]}
        end
        """
      })

    forms = Enum.map(PackageSurface.logic_as_data(root), fn {_, _, form} -> form end)

    assert "attribute rules" in forms
    assert "option condition" in forms
    refute "attribute name" in forms
  end

  @tag subject: "platform/FR-042/env-reads-1-names-reads-outside"
  test "env_reads/1 names reads outside the Config module", %{tmp_dir: tmp} do
    root =
      package(tmp, %{
        "lib/pkg/config.ex" => """
        defmodule Pkg.Config do
          def get(key), do: Application.get_env(:pkg, key, nil)
        end
        """,
        "lib/pkg/worker.ex" => """
        defmodule Pkg.Worker do
          def a, do: Application.fetch_env!(:pkg, :a)
          def b, do: Pkg.Config.get(:b)
        end
        """
      })

    assert [{"lib/pkg/worker.ex", 2}] = PackageSurface.env_reads(root)
  end

  @tag subject: "platform/FR-063/dsl-errors-1-names-raises-without-a-path"
  test "dsl_errors/1 names DslError raises without a path", %{tmp_dir: tmp} do
    root =
      package(tmp, %{
        "lib/pkg/verifier.ex" => """
        defmodule Pkg.Verifier do
          alias Spark.Error.DslError
          def a, do: raise(DslError, message: "no path")
          def b, do: raise(Spark.Error.DslError, message: "x", path: [:a])
          def c, do: Spark.Error.DslError.exception(message: "no path")
        end
        """
      })

    assert [{"lib/pkg/verifier.ex", 3}, {"lib/pkg/verifier.ex", 5}] =
             PackageSurface.dsl_errors(root)
  end

  @tag scenario: "testing/FR-291/S1"
  test "a read through another package's Config wrapper is an env row", %{tmp_dir: tmp} do
    root =
      package(tmp, %{
        "lib/pkg/rates.ex" => """
        defmodule Pkg.Rates do
          def all, do: Lagrange.Config.get_env(:pkg, Pkg.Rates, [])
          def own, do: Pkg.Config.get_env(:pkg, :own)
        end
        """
      })

    assert [{"lib/pkg/rates.ex", 2}] = PackageSurface.env_reads(root)
    assert {baseline, _ceiling} = PackageSurface.render(root, PackageSurface.uses([], root))
    assert baseline =~ "env lib/pkg/rates.ex 1"
  end

  @tag scenario: "testing/FR-291/S2"
  test "a runtime OS env read is reported by file, line and variable", %{tmp_dir: tmp} do
    root =
      package(tmp, %{
        "lib/pkg/url.ex" => """
        defmodule Pkg.Url do
          def base, do: System.get_env("IDENTITY_BASE_URL")
          def token, do: Lagrange.Env.get("PKG_TOKEN")
        end
        """
      })

    problems = PackageSurface.problems(root, PackageSurface.uses([], root))
    assert "lib/pkg/url.ex:2 reads the OS env IDENTITY_BASE_URL (platform/FR-070)" in problems
    assert "lib/pkg/url.ex:3 reads the OS env PKG_TOKEN (platform/FR-070)" in problems
  end

  @tag scenario: "testing/FR-291/S3"
  test "a read inside a raise message or an exempt file is not reported", %{tmp_dir: tmp} do
    root =
      package(tmp, %{
        "lib/pkg/url.ex" => ~S'''
        defmodule Pkg.Url do
          def base do
            Lagrange.Config.get_env(:pkg, :base_url) ||
              raise """
              Set it in `config/runtime.exs`, e.g. System.get_env("IDENTITY_BASE_URL")
              """
          end
        end
        ''',
        "lib/mix/tasks/pkg.preflight.ex" => """
        defmodule Mix.Tasks.Pkg.Preflight do
          def run(_args), do: System.get_env("PKG_DB_AUTOSTART")
        end
        """
      })

    exempt = [Path.join(root, "lib/mix/tasks/pkg.preflight.ex")]
    assert PackageSurface.os_env_reads(root, exempt) == []
  end

  test "an old name past the package's ceiling is reported, a contract name is not", %{
    tmp_dir: tmp
  } do
    root =
      package(tmp, %{
        "lib/pkg/names.ex" => """
        defmodule Pkg.Names do
          def db, do: "AXONN_DB_HOST"
          def lock, do: "axonn_test_roles"
        end
        """
      })

    rule = {~r/AXONN_\w*|axonn[-_.]\w*/, ["AXONN_DB_"]}

    assert PackageSurface.old_names(root, rule) == [{"lib/pkg/names.ex", 3, "axonn_test_roles"}]

    assert PackageSurface.old_name_problems(root, rule) == [
             "old-names.ceiling: 1 old names > 0 (axonn_test_roles) (testing/FR-292)"
           ]

    File.write!(Path.join(root, "old-names.ceiling"), "# one\n1\n")
    assert PackageSurface.old_name_problems(root, rule) == []
    assert PackageSurface.old_name_problems(root, nil) == []
  end
end
