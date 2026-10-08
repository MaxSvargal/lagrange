if Code.ensure_loaded?(Igniter) do
  defmodule AxonnKit.Accounts.Igniter do
    @moduledoc "Applies `AxonnKit.Accounts` to an existing application's files (`design/FR-336`)."

    @files ["mix.exs", ".formatter.exs", ".axonn/plan.json", "AGENTS.md"]
    @globs ["config/*.exs", "lib/**/*.{ex,heex}", "priv/repo/seeds/*.exs"]

    @doc "`igniter`, wired for its plan with `items` added."
    def wire(igniter, items) do
      app = to_string(AxonnKit.app(igniter))

      igniter =
        Enum.reduce(@files, igniter, &Igniter.include_existing_file(&2, &1))
        |> then(fn igniter -> Enum.reduce(@globs, igniter, &Igniter.include_glob(&2, &1)) end)

      files =
        for source <- Rewrite.sources(igniter.rewrite),
            into: %{},
            do: {Rewrite.Source.get(source, :path), Rewrite.Source.get(source, :content)}

      plan =
        case files do
          %{".axonn/plan.json" => json} -> AxonnKit.Plan.decode!(json)
          _none -> AxonnKit.Plan.new(%{})
        end

      files
      |> AxonnKit.Accounts.wire(app, %{plan | items: Enum.uniq(plan.items ++ items)})
      |> Enum.reduce(igniter, fn {path, content}, igniter ->
        case Map.fetch(files, path) do
          {:ok, ^content} -> igniter
          {:ok, _before} -> Igniter.update_file(igniter, path, &Rewrite.Source.update(&1, :content, content))
          :error -> Igniter.create_new_file(igniter, path, content, on_exists: :skip)
        end
      end)
      |> AxonnKit.codegen(List.last(items))
    end
  end
end
