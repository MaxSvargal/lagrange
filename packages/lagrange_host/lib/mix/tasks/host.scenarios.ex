defmodule Mix.Tasks.Host.Scenarios do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Names the Molecule scenarios a diff reaches, or renders their roles"
  @moduledoc """
  Names the Molecule scenarios a git range changes the roles of, or renders what they converge.

      mix host.scenarios affected RANGE
      mix host.scenarios render [NAME]

  `affected`: `RANGE` goes to `git diff --name-only`, so a lane rebased onto `main` passes
  `OLD..NEW`. Each scenario whose converged roles hold a changed file is printed on a
  line of its own. A changed file under the Ansible tree outside every role names every
  scenario, and a changed file in a scenario's own folder names that scenario alone
  (`testing/FR-1005`).

  `render`: renders every task and template each scenario, or scenario `NAME`, converges,
  with no container (`testing/FR-1004`). A name undefined where a task uses it fails the
  run, naming the scenario, the file, the line and the name. A name the scenario's
  `molecule.yml` lists under `provisioner.lagrange_render_unbound`, with a reason, is
  printed and does not fail it.
  """
  use Mix.Task

  alias LagrangeHost.Molecule

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  # `deps`: `:root` (default the working directory); the rest go to `Molecule.render/4`.
  def run(argv, deps) do
    root = Keyword.get_lazy(deps, :root, &File.cwd!/0)
    config = if File.regular?(Path.join(root, "ops/host.exs")), do: LagrangeHost.load(root)
    command(argv, config, root, Keyword.delete(deps, :root))
  end

  defp command(["affected", range], config, root, _opts) do
    shell = Mix.shell()
    for name <- Molecule.affected(config, root, range), do: shell.info(name)
    :ok
  end

  defp command(["render" | names], config, root, opts) when length(names) <= 1 do
    names = if names == [], do: Molecule.scenarios(config, root), else: names
    undefined = Enum.flat_map(names, &render(config, root, &1, opts))

    case Enum.uniq(for {name, _} <- undefined, do: name) do
      [] ->
        Mix.shell().info("host.scenarios render: #{length(names)} scenario(s), no undefined name")

      failed ->
        Mix.raise(
          "host.scenarios render: #{length(undefined)} undefined name(s) in " <>
            Enum.join(failed, ", ")
        )
    end
  end

  defp command(_argv, _config, _root, _opts),
    do: Mix.raise("usage: mix host.scenarios affected RANGE | render [NAME]")

  defp render(config, root, name, opts) do
    shell = Mix.shell()

    for finding <- Molecule.render(config, root, name, opts),
        reduce: [] do
      undefined ->
        case finding do
          %{kind: :undefined, file: file, line: line, name: unbound} ->
            shell.error("  #{name}: #{relative(file, root)}:#{line}: #{unbound} is undefined")
            [{name, unbound} | undefined]

          %{kind: :listed, name: listed, reason: reason} ->
            shell.info("  #{name}: #{listed} is listed unbound: #{reason}")
            undefined

          %{kind: :unfollowed, file: file, line: line, what: what} ->
            shell.info("  #{name}: #{relative(file, root)}:#{line}: not followed: #{what}")
            undefined
        end
    end
    |> Enum.reverse()
  end

  # macOS gives `/tmp` and `/var` as links into `/private`, and Python resolves them.
  defp relative(file, root), do: Path.relative_to(unlinked(file), unlinked(root))

  defp unlinked(path), do: path |> Path.expand() |> String.replace_prefix("/private/", "/")
end
