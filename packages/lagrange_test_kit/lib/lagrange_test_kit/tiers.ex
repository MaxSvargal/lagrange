defmodule LagrangeTestKit.Tiers do
  @moduledoc """
  The tier registry (`testing/FR-031`, `testing/FR-1135`): the generic tiers
  in `tiers.exs` beside this file, and the product's tier file, whose
  entries add tiers or extend a generic one of the same tag with where it
  runs. The product's file is `.gatehouse.exs` `tests: [tiers:]`, default
  `ops/tiers.exs`, and its module is the one the file defines. A tier is on
  when its `switch:` variable is `1` or `true`, or its `probe:` answers
  true.
  """
  @moduledoc tier: :public

  @compile {:no_warn_undefined, Gatehouse.Config}

  @generic {LagrangeTestKit.Tiers.Generic, Path.expand("tiers.exs", __DIR__)}
  @fields [:tag, :needs, :turned_on, :runs_in, :switch, :probe]
  @default_file "ops/tiers.exs"

  @type tier :: %{required(:tag) => atom(), optional(atom()) => term()}

  @doc """
  Every tier of the project at `root` (default: the Gatehouse root, else
  the nearest directory up to two above the working one holding
  `.gatehouse.exs`), generic first, each with every field.
  """
  @spec all(Path.t() | nil) :: [tier()]
  def all(root \\ nil) do
    [@generic, product(root || root())]
    |> Enum.flat_map(&read/1)
    |> Enum.reduce([], fn entry, acc ->
      case Enum.find_index(acc, &(&1[:tag] == entry[:tag])) do
        nil -> acc ++ [entry]
        at -> List.update_at(acc, at, &Keyword.merge(&1, entry))
      end
    end)
    |> Enum.map(&Map.merge(Map.new(@fields, fn field -> {field, nil} end), Map.new(&1)))
  end

  @doc "The product tier file of the project at `root`, absolute, whether or not it exists."
  @spec file(Path.t()) :: Path.t()
  def file(root),
    do: Path.expand(tests(Path.join(root, ".gatehouse.exs"))[:tiers] || @default_file, root)

  @doc false
  @spec serial_tags(Path.t() | nil) :: [atom()]
  def serial_tags(root \\ nil),
    do: tests(Path.join(root || root(), ".gatehouse.exs"))[:serial_tags] || []

  defp tests(config) do
    case File.stat(config, time: :posix) do
      {:ok, %{mtime: mtime}} ->
        key = {__MODULE__, config}

        case :persistent_term.get(key, nil) do
          {^mtime, tests} ->
            tests

          _stale ->
            tests = tests_section(config)
            :persistent_term.put(key, {mtime, tests})
            tests
        end

      {:error, _} ->
        []
    end
  end

  defp tests_section(config) do
    with {settings, _binding} when is_list(settings) <- Code.eval_file(config),
         tests when is_list(tests) <- settings[:tests] do
      tests
    else
      _ -> []
    end
  end

  defp root do
    cond do
      Code.ensure_loaded?(Gatehouse.Config) -> Gatehouse.Config.root()
      config = project_file(".gatehouse.exs") -> Path.dirname(config)
      true -> File.cwd!()
    end
  end

  defp product(root) do
    path = file(root)
    {defined(path), path}
  end

  defp defined(path) do
    with {:ok, source} <- File.read(path),
         {:ok, ast} <- Code.string_to_quoted(source),
         {:defmodule, _, [{:__aliases__, _, parts} | _]} <- find_defmodule(ast) do
      Module.concat(parts)
    else
      _ -> nil
    end
  end

  defp find_defmodule({:defmodule, _, _} = node), do: node
  defp find_defmodule({:__block__, _, nodes}), do: Enum.find_value(nodes, &find_defmodule/1)
  defp find_defmodule(_node), do: nil

  @doc false
  @spec tags() :: [atom()]
  def tags, do: Enum.map(all(), & &1.tag)

  @doc "The first `rel` under the working directory or the two above it, or `nil`."
  @spec project_file(Path.t()) :: Path.t() | nil
  def project_file(rel) do
    ["", "..", "../.."]
    |> Enum.map(&Path.expand(Path.join(&1, rel)))
    |> Enum.find(&File.regular?/1)
  end

  defp read({nil, _path}), do: []

  defp read({module, path}) do
    if not Code.ensure_loaded?(module) and File.regular?(path), do: Code.require_file(path)
    if Code.ensure_loaded?(module), do: apply(module, :entries, []), else: []
  end

  @doc false
  @spec on?(tier(), map(), map()) :: boolean()
  def on?(tier, env, probes \\ %{}) do
    cond do
      probe = probes[tier.tag] -> probe.(env) == true
      tier.switch -> env[tier.switch] in ["1", "true"]
      tier.probe -> tier.probe.(env) == true
      true -> false
    end
  end
end
