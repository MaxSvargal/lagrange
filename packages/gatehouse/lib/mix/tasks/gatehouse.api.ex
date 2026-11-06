defmodule Mix.Tasks.Gatehouse.Api do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks or rewrites each package's api.snapshot and test_kit.snapshot"
  @moduledoc """
  Checks each package's `api.snapshot`, and the `test_kit.snapshot` of one
  with a `test_kit/` directory, against its source and changelog
  (`Gatehouse.PackageSurface.Api`), or rewrites them.

      mix gatehouse.api                    # checks every package
      mix gatehouse.api --write            # rewrites every package's snapshot
      mix gatehouse.api --write gatehouse  # rewrites the named packages'

  The packages are the `package_surface: [packages:]` glob of `.gatehouse.exs`.
  """
  use Mix.Task

  alias Gatehouse.PackageSurface
  alias Gatehouse.PackageSurface.Api

  @impl Mix.Task
  def run(args) do
    {opts, names} = OptionParser.parse!(args, strict: [write: :boolean])
    root = Gatehouse.Config.root()
    packages = root |> PackageSurface.packages() |> select(names)

    listings = for package <- packages, listing <- Api.listings(package), do: {package, listing}

    if opts[:write] do
      for {package, listing} <- listings do
        File.write!(Path.join(package, Api.snapshot(listing)), Api.render(package, listing))

        Mix.shell().info(
          "gatehouse.api: wrote #{Path.relative_to(package, root)}/#{Api.snapshot(listing)}"
        )
      end
    else
      case for(
             {:ok, {package, problems}} <-
               Task.async_stream(
                 listings,
                 fn {package, listing} -> {package, Api.problems(package, :head, listing)} end,
                 timeout: :infinity
               ),
             problem <- problems,
             do: "#{Path.relative_to(package, root)}: #{problem}"
           ) do
        [] -> Mix.shell().info("gatehouse.api: #{length(listings)} snapshot(s) match")
        problems -> Mix.raise(Enum.join(problems, "\n"))
      end
    end
  end

  defp select(packages, []), do: packages

  defp select(packages, names) do
    for name <- names do
      Enum.find(packages, &(Path.basename(&1) == Path.basename(name))) ||
        Mix.raise("gatehouse.api: no package #{name}")
    end
  end
end
