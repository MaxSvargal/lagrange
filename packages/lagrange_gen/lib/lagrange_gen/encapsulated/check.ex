if Code.ensure_loaded?(Gatehouse.Check) do
  defmodule LagrangeGen.Encapsulated.Check do
    @moduledoc """
    `LagrangeGen.Encapsulated` as a `Gatehouse.Check` a product names in its
    gates (`platform/FR-132`, `testing/FR-1030`): a reference to a library one of
    the product's packages declares encapsulated fails the step, naming the
    file, the line, the module and the package.
    """
    @moduledoc tier: :public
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

    # The libraries each dependency declares encapsulated, under its directory name.
    # `env` gives an app's application env; a test passes its own instead of writing
    # the global one.
    @doc false
    @spec declared((atom() -> keyword())) :: %{String.t() => [module()]}
    def declared(env \\ &app_env/1) do
      for {app, path} <- Mix.Project.deps_paths(),
          libraries = Keyword.get(env.(app), :lagrange_encapsulates, []),
          libraries != [],
          into: %{},
          do: {Path.basename(path), libraries}
    end

    defp app_env(app) do
      Application.load(app)
      Application.get_all_env(app)
    end
  end
end
