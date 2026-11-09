defmodule Mix.Tasks.Host.Rehearse do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Rehearses a fixture, or a Molecule scenario, without a host"
  @moduledoc """
  Builds and seals a fixture product's release with the package's scripts and
  syntax-checks its playbook against the package's roles.

      mix host.rehearse demo [--json]

  The argument names a fixture under the package's `test/fixtures`, or a directory.

      mix host.rehearse backups

  An argument naming a Molecule scenario of the product's `ops/ansible/molecule` or the
  package's runs that scenario against a systemd container, built from the package's
  `Dockerfile.molecule` when the image is missing.

  `--json` prints the result as one `{status, item, detail, next}` object, and the
  scripts' output on stderr.

  A fixture rehearsal builds releases, so it takes the machine's heavy-run turn
  (`Gatehouse.HeavyRun.turn/2`) when Gatehouse is loaded, as a scenario does
  (`testing/FR-1008`).
  """
  use Mix.Task

  alias LagrangeHost.Report

  @heavy_run Gatehouse.HeavyRun

  @impl Mix.Task
  def run(argv) do
    case OptionParser.parse(argv, strict: [json: :boolean]) do
      {opts, [name], []} -> rehearse(name, opts)
      _ -> Mix.raise("usage: mix host.rehearse FIXTURE|SCENARIO [--json]")
    end
  end

  defp rehearse(name, opts) do
    root = File.cwd!()

    config =
      if File.regular?(Path.join(root, "ops/host.exs")), do: LagrangeHost.load(root)

    item =
      case config && LagrangeHost.Molecule.scenario(config, root, name) do
        {:ok, _} -> scenario(config, root, name, opts)
        _ -> in_turn("mix host.rehearse #{name}", fn -> fixture(name, opts) end)
      end

    Report.finish("host.rehearse", [item], opts)
  end

  defp scenario(config, root, name, opts) do
    case LagrangeHost.Molecule.run(config, root, name) do
      :ok -> Report.item("ok", "scenario:#{name}", "passed")
      {:error, step, output} -> failed(name, step, output, opts)
    end
  end

  defp in_turn(label, fun) do
    if Code.ensure_loaded?(@heavy_run),
      do: apply(@heavy_run, :turn, [label, fun]),
      else: fun.()
  end

  defp fixture(name, opts) do
    work = Path.join(System.tmp_dir!(), "host-rehearse-#{System.unique_integer([:positive])}")

    try do
      case LagrangeHost.Rehearse.run(LagrangeHost.Rehearse.fixture(name), work) do
        {:ok, report} ->
          Report.item("ok", "release", "#{report.release} #{report.sha} is current")

        {:error, step, output} ->
          failed(name, step, output, opts)
      end
    after
      File.rm_rf(work)
    end
  end

  defp failed(name, step, output, opts) do
    IO.write(if(opts[:json], do: :stderr, else: :stdio), output)
    Report.item("fail", "rehearse:#{name}", "#{step} failed", "mix host.rehearse #{name}")
  end
end
