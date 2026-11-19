if Code.ensure_loaded?(Gatehouse.Check) do
  defmodule LagrangeGen.Encapsulated.Check do
    @moduledoc """
    `LagrangeGen.Encapsulated` as a `Gatehouse.Check` a product names in its
    gates (`platform/FR-132`, `testing/FR-1030`): a reference to a library one of
    the product's packages declares encapsulated fails the step, naming the
    file, the line, the module and the package.
    """
    @behaviour Gatehouse.Check

    alias LagrangeGen.Encapsulated

    @impl Gatehouse.Check
    def blocking?, do: true

    @impl Gatehouse.Check
    def findings(root), do: findings(root, declared())

    @doc false
    @spec findings(Path.t(), %{String.t() => [module()]}) :: [Gatehouse.Finding.t()]
    def findings(root, declared) do
      for reference <- Encapsulated.references(root, declared) do
        struct(Gatehouse.Finding,
          file: reference.file,
          line: reference.line,
          message: Encapsulated.message(reference),
          blocking: true
        )
      end
    end

    defp declared do
      for {app, path} <- Mix.Project.deps_paths(),
          libraries = encapsulates(app),
          libraries != [],
          into: %{},
          do: {Path.basename(path), libraries}
    end

    defp encapsulates(app) do
      Application.load(app)
      Keyword.get(Application.get_all_env(app), :lagrange_encapsulates, [])
    end
  end
end
