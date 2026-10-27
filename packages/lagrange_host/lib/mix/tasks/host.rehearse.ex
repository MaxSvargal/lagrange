defmodule Mix.Tasks.Host.Rehearse do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Rehearses a fixture, or a Molecule scenario, without a host"
  @moduledoc """
  Builds and seals a fixture product's release with the package's scripts and
  syntax-checks its playbook against the package's roles.

      mix host.rehearse demo

  The argument names a fixture under the package's `test/fixtures`, or a directory.

      mix host.rehearse backups

  An argument naming a Molecule scenario of the product's `ops/ansible/molecule` or the
  package's runs that scenario against a systemd container, built from the package's
  `Dockerfile.molecule` when the image is missing.
  """
  use Mix.Task

  @impl Mix.Task
  def run([name]) do
    root = File.cwd!()

    config =
      if File.regular?(Path.join(root, "ops/host.exs")), do: LagrangeHost.load(root)

    case config && LagrangeHost.Molecule.scenario(config, root, name) do
      {:ok, _} -> scenario(config, root, name)
      _ -> fixture(name)
    end
  end

  def run(_), do: Mix.raise("usage: mix host.rehearse FIXTURE|SCENARIO")

  defp scenario(config, root, name) do
    case LagrangeHost.Molecule.run(config, root, name) do
      :ok -> Mix.shell().info("host.rehearse: scenario #{name} passed")
      {:error, step, output} -> Mix.raise("host.rehearse: #{step} failed\n#{output}")
    end
  end

  defp fixture(name) do
    work = Path.join(System.tmp_dir!(), "host-rehearse-#{System.unique_integer([:positive])}")

    try do
      case LagrangeHost.Rehearse.run(LagrangeHost.Rehearse.fixture(name), work) do
        {:ok, report} ->
          Mix.shell().info("host.rehearse: #{report.release} #{report.sha} is current")

        {:error, step, output} ->
          Mix.raise("host.rehearse: #{step} failed\n#{output}")
      end
    after
      File.rm_rf(work)
    end
  end
end
