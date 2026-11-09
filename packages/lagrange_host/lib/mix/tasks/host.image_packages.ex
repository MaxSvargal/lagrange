defmodule Mix.Tasks.Host.ImagePackages do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Writes or checks the Molecule image's packages.list"
  @moduledoc """
  Writes `priv/molecule/packages.list`, the union of each package role's
  `lagrange_<role>_packages`, which the image's `pkgs` stage installs
  (`testing/FR-1090`).

      mix host.image_packages          # writes the list
      mix host.image_packages --check  # fails naming each package that differs
  """
  use Mix.Task

  alias LagrangeHost.Molecule.Image

  @impl Mix.Task
  def run(argv) do
    Mix.Task.run("loadpaths")
    roots = LagrangeHost.Playbook.package_dirs()

    case argv do
      [] ->
        Image.write(roots, Image.dir())
        Mix.shell().info("wrote #{Path.join(Image.dir(), "packages.list")}")

      ["--check"] ->
        case Image.drift(roots, Image.dir()) do
          :ok -> :ok
          {:error, text} -> Mix.raise(text <> " Run `mix host.image_packages`.")
        end

      _ ->
        Mix.raise("usage: mix host.image_packages [--check]")
    end
  end
end
