defmodule Ops.CheatSheets do
  @moduledoc """
  Each package's Spark extensions documented from their declaration
  (`platform/FR-063`): `packages/<pkg>/documentation/dsls/DSL-<Extension>.md`,
  written by `Spark.CheatSheet` and listed in the package's docs extras.
  """

  @command "mix ops.cheat_sheets"

  @doc "Each Spark extension a package under `root` compiles, with the path of its reference."
  @spec extensions(Path.t()) :: [{module(), Path.t()}]
  def extensions(root) do
    for mix <- Path.wildcard(Path.join(root, "packages/*/mix.exs")),
        [_, app] <- [Regex.run(~r/\bapp:\s*:(\w+)/, File.read!(mix))],
        app = String.to_atom(app),
        Application.load(app) in [:ok, {:error, {:already_loaded, app}}],
        module <- Application.spec(app, :modules) || [],
        extension?(module),
        do: {module, reference(Path.dirname(mix), module)}
  end

  @doc "The reference file of `extension` in `package`."
  def reference(package, extension),
    do: Path.join([package, "documentation/dsls", "DSL-#{inspect(extension)}.md"])

  @doc "Each extension whose reference differs from what `Spark.CheatSheet` writes, with the command that rewrites it."
  @spec problems([{module(), Path.t()}]) :: [String.t()]
  def problems(pairs) do
    for {extension, path} <- pairs,
        File.read(path) != {:ok, Spark.CheatSheet.cheat_sheet(extension)},
        do:
          "#{inspect(extension)}: #{Path.relative_to_cwd(path)} differs from its DSL; run `#{@command}`"
  end

  @doc "Writes each extension's reference."
  def write(pairs) do
    for {extension, path} <- pairs do
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, Spark.CheatSheet.cheat_sheet(extension))
    end
  end

  defp extension?(module) do
    Code.ensure_loaded?(module) and
      Spark.Dsl.Extension in List.flatten(
        Keyword.get_values(module.module_info(:attributes), :behaviour)
      )
  end
end
