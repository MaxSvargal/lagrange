defmodule Mix.Tasks.Ops.ContextExports do
  @shortdoc "Checks each context's public surface"

  @moduledoc """
  Check each context's public surface. From the repository root:

      mix ops.context_exports
      mix ops.context_exports --seed [PATH]

  With no flag it prints each reference to an unexported module, each listed
  export nothing outside its context names, each listed export that Ash
  domains already export, and each context whose count differs from its
  ceiling. It exits 1 on an unexported reference or a listing a domain
  already exports. An unused export and a ceiling drift are reported: the
  products that name an export live outside this repository.

  `--seed` writes the first declaration, every module reached from outside
  today, to `ops/contexts.exs` or PATH. It refuses when the target exists.
  """
  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(argv) do
    repo_root = File.cwd!()

    case argv do
      ["--seed" | rest] ->
        target =
          case rest do
            [path] -> Path.expand(path)
            [] -> Path.join(repo_root, Ops.ContextExports.declaration_path())
          end

        if File.exists?(target) do
          IO.puts(:stderr, "#{target} exists; the seed writes only a new file")
          exit({:shutdown, 1})
        end

        layers = Ops.DomainGraph.layers()
        File.write!(target, Ops.ContextExports.seed(repo_root, layers))
        IO.puts("wrote #{target}")

      [] ->
        declaration = Ops.ContextExports.contexts(repo_root)
        violations = Ops.ContextExports.violations(repo_root, declaration)
        unused = Ops.ContextExports.unused(repo_root, declaration)
        generated = Ops.ContextExports.generated_listings(declaration)
        ceilings = Ops.ContextExports.ceilings(repo_root)
        drift = Ops.ContextExports.ceiling_drift(declaration, ceilings)

        IO.puts("#{length(violations)} references to unexported modules:")
        for {file, module} <- violations, do: IO.puts("  #{file}  #{inspect(module)}")

        IO.puts("")
        IO.puts("#{length(unused)} listed exports nothing outside names:")
        for module <- unused, do: IO.puts("  #{inspect(module)}")

        IO.puts("")
        IO.puts("#{length(generated)} listed exports an Ash domain already exports:")
        for module <- generated, do: IO.puts("  #{inspect(module)}")

        IO.puts("")
        IO.puts("listed exports per context, against #{Ops.ContextExports.ceilings_path()}:")

        for {name, entry} <- Enum.sort_by(declaration, fn {_n, e} -> -length(e[:exports]) end) do
          IO.puts(
            "  #{String.pad_trailing(name, 14)} #{length(entry[:exports])} / #{ceilings[name] || "none"}"
          )
        end

        for {name, count, ceiling} <- drift,
            do: IO.puts("reported: #{name} lists #{count} exports against its ceiling #{ceiling}")

        if violations != [] or generated != [], do: exit({:shutdown, 1})
    end
  end
end
