defmodule Mix.Tasks.Lagrange.Engine.Lint.Examples do
  use Boundary, classify_to: Lagrange.Engine
  @shortdoc "Refuses a changed action with no companion and no untested reason"

  @moduledoc """
  Every action whose lines a diff touches, on a resource of the project's
  `ash_domains` that uses `Lagrange.Resource.Verification`, has a companion
  (`*_examples_test.exs` under an app's `test/`) or an `untested` reason
  (`verification/FR-009`, `verification/FR-1075`). Runs with `MIX_ENV=test`.

      mix lagrange.engine.lint.examples                  # every verified action
      mix lagrange.engine.lint.examples --path <file>... # the lines changed in each
      mix lagrange.engine.lint.examples --ceiling <file> # fails over the count it holds

  A `--path` reads the lines `git diff -U0 HEAD` changed in it, or every line
  of an untracked file. Companions are read from source. With no
  `--ceiling` the count of `untested` reasons is printed and passes.
  """
  use Mix.Task

  @compile {:no_warn_undefined, Lagrange.Examples.Lint}

  @requirements ["app.config"]

  @impl Mix.Task
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: [path: :keep, ceiling: :string])

    unless Code.ensure_loaded?(Lagrange.Examples.Lint),
      do: Mix.raise("lagrange.engine.lint.examples runs with MIX_ENV=test")

    apps = Mix.Project.apps_paths() || %{Mix.Project.config()[:app] => "."}
    resources = resources(apps)

    subjects =
      case Keyword.get_values(opts, :path) do
        [] -> Lagrange.Examples.Lint.all_subjects(resources)
        paths -> Enum.flat_map(paths, &changed(resources, &1))
      end

    result = Lagrange.Examples.Lint.findings(Enum.uniq(subjects), companions(apps))
    count = Lagrange.Examples.Lint.untested_count(resources)

    Enum.each(result.untested, fn {key, reason} ->
      Mix.shell().info("lint.examples: #{key} untested: #{reason}")
    end)

    if result.missing != [], do: Mix.raise(missing_message(result.missing))

    case ceiling(opts[:ceiling]) do
      ceiling when is_integer(ceiling) and count > ceiling ->
        Mix.raise(
          "lint.examples: #{count} untested reasons exceed the ceiling #{ceiling} in #{opts[:ceiling]}\n" <>
            "Fix: give one of the actions above a `*_examples_test.exs` companion and drop " <>
            "its `untested` reason"
        )

      ceiling ->
        Mix.shell().info(
          "lint.examples: #{length(subjects)} actions covered; untested #{count}" <>
            if(ceiling, do: "/#{ceiling}", else: "")
        )
    end
  end

  defp resources(apps) do
    apps
    |> Enum.flat_map(fn {app, _path} ->
      _loaded = Application.load(app)
      Lagrange.Config.get_env(app, :ash_domains, [])
    end)
    |> Enum.flat_map(&Ash.Domain.Info.resources/1)
    |> Enum.uniq()
  end

  defp changed(resources, path) do
    case System.cmd("git", ["diff", "-U0", "HEAD", "--", path], stderr_to_stdout: true) do
      {"", 0} ->
        untracked(resources, path)

      {diff, 0} ->
        Lagrange.Examples.Lint.changed_subjects(
          resources,
          path,
          Lagrange.Examples.Lint.diff_lines(diff)
        )

      {_error, _status} ->
        untracked(resources, path)
    end
  end

  defp untracked(resources, path) do
    if File.exists?(path),
      do: Lagrange.Examples.Lint.changed_subjects(resources, path, :all),
      else: []
  end

  defp companions(apps) do
    apps
    |> Enum.flat_map(fn {_app, path} ->
      Path.wildcard(under(path, "test/**/*_examples_test.exs"))
    end)
    |> Enum.map(&{&1, File.read!(&1)})
    |> Lagrange.Examples.Lint.companion_subjects()
  end

  defp under(".", glob), do: glob
  defp under(path, glob), do: Path.join(path, glob)

  defp ceiling(nil), do: nil

  defp ceiling(path) do
    case File.read(path) do
      {:ok, text} -> text |> String.trim() |> String.to_integer()
      {:error, reason} -> Mix.raise("lint.examples: cannot read the ceiling #{path}: #{reason}")
    end
  end

  @doc false
  @spec missing_message([String.t()]) :: String.t()
  def missing_message(missing) do
    "lint.examples: no companion and no untested reason for:\n" <>
      Enum.map_join(missing, "\n", &"  #{&1}") <>
      "\nFix: add examples for each in its `*_examples_test.exs` companion, or state why " <>
      "it has none with `untested :action, \"reason\"` in its resource"
  end
end
