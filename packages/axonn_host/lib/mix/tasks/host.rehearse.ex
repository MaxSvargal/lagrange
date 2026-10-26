defmodule Mix.Tasks.Host.Rehearse do
  use Boundary, classify_to: AxonnHost
  @shortdoc "Rehearses a fixture product's host data without a host"
  @moduledoc """
  Builds and seals a fixture product's release with the package's scripts and
  syntax-checks its playbook against the package's roles.

      mix host.rehearse demo

  The argument names a fixture under the package's `test/fixtures`, or a directory.
  """
  use Mix.Task

  @impl Mix.Task
  def run([name]) do
    work = Path.join(System.tmp_dir!(), "host-rehearse-#{System.unique_integer([:positive])}")

    try do
      case AxonnHost.Rehearse.run(AxonnHost.Rehearse.fixture(name), work) do
        {:ok, report} ->
          Mix.shell().info("host.rehearse: #{report.release} #{report.sha} is current")

        {:error, step, output} ->
          Mix.raise("host.rehearse: #{step} failed\n#{output}")
      end
    after
      File.rm_rf(work)
    end
  end

  def run(_), do: Mix.raise("usage: mix host.rehearse FIXTURE")
end
