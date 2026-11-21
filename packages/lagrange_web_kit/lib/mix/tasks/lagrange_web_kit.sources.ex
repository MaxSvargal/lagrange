defmodule Mix.Tasks.LagrangeWebKit.Sources do
  use Boundary, classify_to: LagrangeWebKit

  @moduledoc """
  Writes `assets/css/lagrange_sources.css` in each app directory that has
  `assets/css/app.css`: one Tailwind `@source` line, relative to the file,
  for each Lagrange dependency of the app whose `lib/` holds a template
  (`platform/FR-321`). An unchanged file is left untouched.

      mix lagrange_web_kit.sources [APP_DIR ...]

  With no `APP_DIR`, the current project and, in an umbrella, each child app.
  """
  @shortdoc "Writes the Tailwind sources of the app's Lagrange dependencies"

  use Mix.Task

  @file_name "lagrange_sources.css"
  @header "/* Written by mix lagrange_web_kit.sources from the app's dependency paths. */\n"

  @impl Mix.Task
  def run([]) do
    dirs = ["." | Map.values(Mix.Project.apps_paths() || %{})]
    Enum.each(dirs, &write_app/1)
  end

  def run(dirs), do: Enum.each(dirs, &write_app/1)

  defp write_app(dir) do
    css = Path.expand(Path.join(dir, "assets/css"))

    if File.regular?(Path.join(css, "app.css")) do
      deps = if Path.expand(dir) == File.cwd!(), do: deps_paths(), else: in_app(dir)
      write(Path.join(css, @file_name), content(css, deps))
    end
  end

  defp in_app(dir) do
    app = dir |> Path.expand() |> Path.basename() |> String.to_atom()
    Mix.Project.in_project(app, dir, fn _module -> deps_paths() end)
  end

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
      lib |> Path.join("**/*.ex") |> Path.wildcard() |> Enum.any?(&(File.read!(&1) =~ "~H"))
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
