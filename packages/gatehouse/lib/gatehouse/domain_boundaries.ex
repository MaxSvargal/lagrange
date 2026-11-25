defmodule Gatehouse.DomainBoundaries do
  @moduledoc """
  The `:domain_boundaries` step (`verification/FR-1252`): each Ash domain of
  a product declares its boundary, the project that holds it runs the
  boundary compiler, and no relationship names a resource another domain
  does not export, which the compiler cannot see through the DSL. A file or
  directory not there yet is listed once, as a `path<TAB>reason` row of the
  `boundary:` section's `exemptions:` file.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Config

  @sources ["lib/**/*.ex", "apps/*/lib/**/*.ex", "packages/*/lib/**/*.ex"]
  @compiler ~r/compilers:\s*\[[^\]]*:boundary\b/
  @relationships [:belongs_to, :has_one, :has_many, :many_to_many]

  @spec run(Path.t()) :: :ok | {:error, String.t()}
  def run(root \\ Config.root()) do
    exempt = exempt(root)
    files = files(root)
    domains = for %{domain?: true} = file <- files, do: file

    case for(
           file <- files,
           not Enum.any?(exempt, &(file.path == &1 or String.starts_with?(file.path, &1 <> "/"))),
           why <- domain(root, file) ++ crossings(file, domains),
           do: "#{file.path}: #{why}"
         ) do
      [] -> :ok
      lines -> {:error, Enum.join(lines, "\n")}
    end
  end

  # The files of a domain or of a resource with a relationship.
  defp files(root) do
    for pattern <- @sources,
        path <- Path.wildcard(Path.join(root, pattern)),
        text = File.read!(path),
        text =~ ~r/use Ash\.Domain\b|^\s*relationships\b/m,
        {:ok, {:defmodule, _, [{:__aliases__, _, name}, [do: body]]}} <- [
          Code.string_to_quoted(text)
        ] do
      uses = calls(body, :use)
      boundary = Enum.find_value(uses, &options(&1, [:Boundary]))

      %{
        path: Path.relative_to(path, root),
        name: name,
        domain?: Enum.any?(uses, &(options(&1, [:Ash, :Domain]) != nil)),
        boundary: boundary,
        related: related(body)
      }
    end
  end

  defp domain(_root, %{domain?: false}), do: []

  defp domain(root, file) do
    boundary =
      if file.boundary,
        do: [],
        else: ["an Ash domain with no `use Boundary, top_level?: true, exports: [...]`"]

    mix = Path.join(project(file.path), "mix.exs")

    if compiler?(Path.join(root, mix)),
      do: boundary,
      else:
        boundary ++
          [
            "#{mix} does not run the boundary compiler, `compilers: [:boundary | Mix.compilers()]`"
          ]
  end

  defp compiler?(mix), do: File.regular?(mix) and Regex.match?(@compiler, File.read!(mix))

  defp project(path) do
    case Path.split(path) do
      [group, name | _rest] when group in ["apps", "packages"] -> Path.join(group, name)
      _root -> ""
    end
  end

  defp crossings(file, domains) do
    own = owner(file.name, domains)

    for destination <- file.related,
        %{} = other <- [owner(destination, domains)],
        other != own,
        not exported?(other, destination),
        uniq: true do
      "a relationship to #{show(destination)}, which #{show(other.name)} does not export"
    end
  end

  defp owner(module, domains) do
    domains
    |> Enum.filter(&List.starts_with?(module, &1.name))
    |> Enum.max_by(&length(&1.name), fn -> nil end)
  end

  # A domain with no boundary yet is its own finding, and one with `in: false` is open.
  defp exported?(%{boundary: nil}, _module), do: true

  defp exported?(%{boundary: options, name: domain}, module) do
    exports = Keyword.get(options, :exports, [])
    check = Keyword.get(options, :check, [])

    check[:in] == false or not is_list(exports) or
      Enum.any?(exports, fn
        {:__aliases__, _, name} -> name == module or domain ++ name == module
        {{:__aliases__, _, name}, _except} -> List.starts_with?(module, domain ++ name)
        _other -> false
      end)
  end

  defp related(body) do
    aliases = body |> calls(:alias) |> Enum.flat_map(&aliases/1) |> Map.new()

    for name <- @relationships,
        [_field, {:__aliases__, _, module} | _options] <- calls(body, name) do
      [first | rest] = module
      Map.get(aliases, first, [first]) ++ rest
    end
  end

  defp aliases([{:__aliases__, _, module}]), do: [{List.last(module), module}]

  defp aliases([{{:., _, [{:__aliases__, _, base}, :{}]}, _, names}]),
    do: for({:__aliases__, _, name} <- names, do: {List.last(name), base ++ name})

  defp aliases([{:__aliases__, _, module}, [as: {:__aliases__, _, [short]}]]),
    do: [{short, module}]

  defp aliases(_other), do: []

  defp calls(body, name) do
    {_body, found} =
      Macro.prewalk(body, [], fn
        {^name, _meta, arguments} = call, found when is_list(arguments) ->
          {call, [arguments | found]}

        node, found ->
          {node, found}
      end)

    Enum.reverse(found)
  end

  defp options([{:__aliases__, _, name} | rest], name), do: List.first(rest) || []
  defp options(_use, _name), do: nil

  defp show(module), do: Enum.map_join(module, ".", &Atom.to_string/1)

  defp exempt(root) do
    file =
      Path.join(root, Config.section(:boundary, root)[:exemptions] || "boundary_exemptions.tsv")

    if File.regular?(file) do
      for line <- file |> File.read!() |> String.split("\n", trim: true),
          [path, reason] <- [String.split(line, "\t", parts: 2)],
          String.trim(reason) != "",
          do: path |> String.trim() |> String.trim_trailing("/*")
    else
      []
    end
  end
end
