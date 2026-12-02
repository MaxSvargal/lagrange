defmodule Gatehouse.OpenSpec.ReviewScope do
  @moduledoc """
  The scope source of `mix gatehouse.review` (`verification/FR-906`): each
  Ash resource the diff alters that the `contract.yaml` of its change does
  not declare, which `mix gatehouse.openspec.ash_verify` grades as scope
  creep. A module counts as a resource when it is a compiled Ash resource,
  or its source says `use Ash.Resource`.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Review.Source

  alias Gatehouse.OpenSpec.AshVerify.Claims
  alias Gatehouse.Review.{Diff, Finding}

  @impl true
  def name, do: :scope

  @impl true
  def run(%Diff{change: nil}, _opts),
    do: {:not_run, "no change named: pass --change, or commit with a `Change:` trailer"}

  def run(%Diff{root: root, change: change} = diff, _opts) do
    openspec = Path.join(root, Gatehouse.OpenSpec.settings(root)[:root])
    dir = Path.join(Gatehouse.OpenSpec.Tree.changes_dir(openspec), change)
    path = Path.join(dir, "contract.yaml")

    with true <- File.regular?(path) || {:not_run, "change #{change} has no contract.yaml"},
         {:ok, contract} <- read(path) do
      declared = Claims.modules(contract)
      contract_path = Path.relative_to(path, root)

      {:ok,
       for file <- Diff.files(diff),
           Path.extname(file) == ".ex",
           {name, line} <- resources(diff, file),
           not MapSet.member?(declared, name) do
         Finding.new!(
           source: :scope,
           rule: "scope.undeclared",
           file: file,
           line: line,
           claim:
             "alters the Ash resource #{name}, which #{contract_path} of change #{change} does not declare.",
           failure:
             "`mix gatehouse.openspec.ash_verify #{change}` grades what it adds as scope creep, exit 2.",
           fix:
             "declare #{name} under `resources:` of #{contract_path}, or move this edit to its own change."
         )
       end}
    end
  end

  defp read(path) do
    case Gatehouse.OpenSpec.Contract.yaml(File.read!(path)) do
      {:ok, %{} = contract} -> {:ok, contract}
      {:ok, nil} -> {:ok, %{}}
      _ -> {:not_run, "#{path} is not a YAML mapping"}
    end
  end

  defp resources(diff, file) do
    full = Path.join(diff.root, file)
    source = if File.regular?(full), do: File.read!(full), else: Diff.at_base(diff, file)

    case source && Code.string_to_quoted(source, emit_warnings: false) do
      {:ok, ast} ->
        ast
        |> modules(nil)
        |> Enum.filter(&resource?/1)
        |> Enum.map(&{&1.module, &1.line})

      _ ->
        []
    end
  end

  defp modules({:defmodule, meta, [{:__aliases__, _, parts}, [do: body]]}, parent) do
    module = Enum.map_join(List.wrap(parent) ++ parts, ".", &to_string/1)
    [%{module: module, line: meta[:line] || 1, body: body} | modules(body, module)]
  end

  defp modules({_, _, args}, parent) when is_list(args),
    do: Enum.flat_map(args, &modules(&1, parent))

  defp modules({left, right}, parent), do: modules(left, parent) ++ modules(right, parent)
  defp modules(list, parent) when is_list(list), do: Enum.flat_map(list, &modules(&1, parent))
  defp modules(_, _), do: []

  defp resource?(%{module: module, body: body}) do
    compiled_resource?(module) or uses_ash_resource?(body)
  end

  defp compiled_resource?(name) do
    module = String.to_existing_atom("Elixir." <> name)

    Code.ensure_loaded?(module) and function_exported?(module, :spark_is, 0) and
      module.spark_is() == Ash.Resource
  rescue
    ArgumentError -> false
  end

  defp uses_ash_resource?(body) do
    statements =
      case body do
        {:__block__, _, list} -> list
        single -> [single]
      end

    Enum.any?(statements, &match?({:use, _, [{:__aliases__, _, [:Ash, :Resource]} | _]}, &1))
  end
end
