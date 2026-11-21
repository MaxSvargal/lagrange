defmodule Mix.Tasks.LagrangeWebKit.Sources do
  use Boundary, classify_to: LagrangeWebKit

  @moduledoc """
  Writes `assets/css/lagrange_sources.css` in each app directory that has
  `assets/css/app.css`: one Tailwind `@source` line, relative to the file,
  for each Lagrange dependency of the app whose `lib/` holds a template
  (`platform/FR-321`). An unchanged file is left untouched.

      mix lagrange_web_kit.sources [APP_DIR ...]

  With no `APP_DIR`, the current project and, in an umbrella, each child app.
  An `APP_DIR` that is neither is named and skipped.
  """
  @shortdoc "Writes the Tailwind sources of the app's Lagrange dependencies"

  use Mix.Task

  @file_name "lagrange_sources.css"
  @header "/* Written by mix lagrange_web_kit.sources from the app's dependency paths. */\n"

  @impl Mix.Task
  def run(dirs) do
    apps = [{nil, "."} | Enum.to_list(Mix.Project.apps_paths() || %{})]
    Enum.each(pick(apps, dirs), &write_app/1)
  end

  defp pick(apps, []), do: apps

  defp pick(apps, dirs) do
    known = Map.new(apps, fn {app, dir} -> {Path.expand(dir), app} end)

    Enum.flat_map(dirs, fn dir ->
      case Map.fetch(known, Path.expand(dir)) do
        {:ok, app} ->
          [{app, dir}]

        :error ->
          Mix.shell().error("#{dir} is neither this project nor one of its apps; skipped")
          []
      end
    end)
  end

  defp write_app({app, dir}) do
    css = Path.expand(Path.join(dir, "assets/css"))

    if File.regular?(Path.join(css, "app.css")) do
      deps = if app, do: in_app(app, dir), else: deps_paths()
      write(Path.join(css, @file_name), content(css, deps))
    end
  end

  defp in_app(app, dir), do: Mix.Project.in_project(app, dir, fn _module -> deps_paths() end)

  defp deps_paths, do: Mix.Project.deps_paths()

  defp content(css, deps) do
    lines =
      for {app, path} <- Enum.sort(deps),
          lagrange?(app, path, deps),
          templates?(Path.join(path, "lib")),
          do: ~s(@source "#{Path.relative_to(Path.join(path, "lib"), css, force: true)}";\n)

    @header <> Enum.join(lines)
  end

  defp lagrange?(app, path, deps) do
    String.starts_with?(Atom.to_string(app), "lagrange_") or
      (Path.basename(Path.dirname(path)) == "packages" and
         Path.dirname(path) == Path.dirname(deps[:lagrange_kernel] || ""))
  end

  defp templates?(lib) do
    Path.wildcard(Path.join(lib, "**/*.heex")) != [] or
      lib |> Path.join("**/*.ex") |> Path.wildcard() |> Enum.any?(&(File.read!(&1) =~ ~r/~H["']/))
  end

  defp write(path, content) do
    case File.read(path) do
      {:ok, ^content} ->
        :ok

      _missing_or_changed ->
        File.write!(path, content)
        Mix.shell().info("* writing #{Path.relative_to_cwd(path)}")
    end
  end
end
