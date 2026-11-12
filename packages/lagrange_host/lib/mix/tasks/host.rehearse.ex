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
  `Dockerfile.molecule` when the image is missing. In a directory without `ops/host.exs`,
  as the Lagrange checkout, a package's scenario runs against the demo product root the
  package ships (`LagrangeHost.demo_root/0`, `deployment/FR-226`).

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
  def run(argv), do: run(argv, [])

  @doc false
  # `deps`: `:root` (default: the working directory), `:fixture` (rehearses a fixture by
  # name), and `:runner`, `:state`, `:port`, `:image_dir` for `LagrangeHost.Molecule.run/4`.
  def run(argv, deps) do
    case OptionParser.parse(argv, strict: [json: :boolean]) do
      {opts, [name], []} -> rehearse(name, opts, deps)
      _ -> Mix.raise("usage: mix host.rehearse FIXTURE|SCENARIO [--json]")
    end
  end

  defp rehearse(name, opts, deps) do
    {config, root} = product_root(Keyword.get_lazy(deps, :root, &File.cwd!/0))
    fixture = Keyword.get(deps, :fixture, &fixture/2)

    item =
      case LagrangeHost.Molecule.scenario(config, root, name) do
        {:ok, _} ->
          scenario(config, root, name, opts, deps)

        :error ->
          in_turn("mix host.rehearse #{name}", fn -> fixture.(name, opts) end)
      end

    Report.finish("host.rehearse", [item], opts)
  end

  # The working directory's own root when it keeps `ops/host.exs`, else the package's demo root.
  defp product_root(cwd) do
    root =
      if File.regular?(Path.join(cwd, "ops/host.exs")), do: cwd, else: LagrangeHost.demo_root()

    {LagrangeHost.load(root), root}
  end

  defp scenario(config, root, name, opts, deps) do
    molecule = Keyword.take(deps, [:runner, :state, :port, :image_dir])

    case LagrangeHost.Molecule.run(config, root, name, molecule) do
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
