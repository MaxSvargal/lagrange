defmodule Mix.Tasks.Lagrange.Engine.LintExamplesDomainsTest do
  @moduledoc """
  `mix lagrange.engine.lint.examples` lints the resources of the Ash domains
  each app of the project names in its `ash_domains`, and none for an app
  that names none.
  """
  # guards: Mix.Tasks.Lagrange.Engine.Lint.Examples
  # Sync: node_cwd -- each case runs the task inside a fixture umbrella, which changes the working directory.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Engine.Test.LintBooks
  alias Mix.Tasks.Lagrange.Engine.Lint.Examples

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup do
    on_exit(fn ->
      for app <- [:lint_domains_books, :lint_domains_bare], do: :application.unload(app)
    end)
  end

  @tag subject: "verification/FR-009/lint-examples-reads-each-app-s-ash-domains"
  test "an app's ash_domains are linted and an app that names none adds nothing", %{
    tmp_dir: dir
  } do
    load(:lint_domains_books, ash_domains: [LintBooks])
    load(:lint_domains_bare, [])
    umbrella(dir, [:lint_domains_books, :lint_domains_bare])

    output = capture_io(fn -> in_umbrella(dir, fn -> Examples.run([]) end) end)

    key = Lagrange.Examples.Info.key({LintBooks.Ledger, :read})
    assert output =~ "lint.examples: #{key} untested: a fixture of the domains test"
    assert output =~ "lint.examples: 1 actions covered; untested 1"
  end

  @tag subject: "verification/FR-009/lint-examples-lints-nothing-for-an-app-with-no-domain"
  test "an umbrella whose apps name no domain lints nothing", %{tmp_dir: dir} do
    load(:lint_domains_bare, [])
    umbrella(dir, [:lint_domains_bare])

    output = capture_io(fn -> in_umbrella(dir, fn -> Examples.run([]) end) end)

    assert output =~ "lint.examples: 0 actions covered; untested 0"
  end

  defp load(app, env) do
    :ok =
      :application.load(
        {:application, app, [description: ~c"fixture", vsn: ~c"0.1.0", modules: [], env: env]}
      )
  end

  defp umbrella(dir, apps) do
    name = "LintDomains#{System.unique_integer([:positive])}"

    files =
      Map.new(apps, fn app ->
        {"apps/#{app}/mix.exs",
         """
         defmodule #{name}.#{Macro.camelize(Atom.to_string(app))}.MixProject do
           use Mix.Project
           def project, do: [app: #{inspect(app)}, version: "0.1.0"]
         end
         """}
      end)

    files
    |> Map.put("mix.exs", """
    defmodule #{name}.MixProject do
      use Mix.Project
      def project, do: [apps_path: "apps", deps: []]
    end
    """)
    |> Enum.each(fn {path, body} ->
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), body)
    end)
  end

  # A project name per case: Mix keeps the apps of a project it has read by its name.
  defp in_umbrella(dir, fun) do
    project = :"lint_domains_fixture_#{System.unique_integer([:positive])}"
    Mix.Project.in_project(project, dir, fn _ -> fun.() end)
  end
end
