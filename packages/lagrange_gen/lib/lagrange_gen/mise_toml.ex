defmodule LagrangeGen.MiseToml do
  @moduledoc """
  A product's `mise.toml`, written from the pins of the Lagrange it resolved,
  with the `setup` task that `mise run setup` runs (`platform/FR-335`). A tool
  the product pins itself stays.
  """
  @moduledoc tier: :public

  @setup ~s([tasks.setup]\nrun = ["mise install", "mix setup"]\n)
  @pin ~r/^\s*"?([^"=\s]+)"?\s*=\s*"([^"]+)"/

  @doc "The framework's `mise.toml` beside the resolved `lagrange_gen`, or `nil`."
  def framework_path do
    deps = Mix.Project.deps_paths()
    gen = deps[:lagrange_gen] || Path.expand("../..", __DIR__)

    [deps[:lagrange], Path.expand("../..", gen)]
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&Path.join(&1, "mise.toml"))
    |> Enum.find(&File.regular?/1)
  end

  @doc "`product` (`nil` when it has none) with `framework`'s pins and the `setup` task."
  def merge(nil, framework), do: merge("", framework)

  def merge(product, framework) do
    pins = framework |> section("tools") |> Enum.flat_map(&pin/1)
    names = MapSet.new(pins, &elem(&1, 0))

    {before, tools, rest} = split(product)

    own =
      Enum.reject(tools, fn line ->
        case pin(line) do
          [{name, _version}] -> MapSet.member?(names, name)
          [] -> false
        end
      end)

    table =
      ["[tools]" | Enum.map(pins, fn {name, version} -> ~s(#{key(name)} = "#{version}") end)] ++
        Enum.reject(own, &(String.trim(&1) == ""))

    text =
      [before, Enum.join(table, "\n") <> "\n", rest]
      |> Enum.reject(&(&1 == ""))
      |> Enum.join("\n")

    if text =~ ~r/^\[tasks\.setup\]/m,
      do: String.trim_trailing(text) <> "\n",
      else: String.trim_trailing(text) <> "\n\n" <> @setup
  end

  defp key(name), do: if(name =~ ~r/^[A-Za-z0-9_-]+$/, do: name, else: inspect(name))

  defp pin(line) do
    case Regex.run(@pin, line) do
      [_all, name, version] -> [{name, version}]
      nil -> []
    end
  end

  defp section(text, name) do
    {_before, lines, _rest} = split(text, name)
    lines
  end

  defp split(text, name \\ "tools") do
    lines = String.split(text, "\n")
    header = "[#{name}]"

    case Enum.find_index(lines, &(String.trim(&1) == header)) do
      nil ->
        {String.trim_trailing(text), [], ""}

      start ->
        {before, [_header | after_header]} = Enum.split(lines, start)
        {body, rest} = Enum.split_while(after_header, &(not String.starts_with?(&1, "[")))

        {before |> Enum.join("\n") |> String.trim_trailing(), body,
         rest |> Enum.join("\n") |> String.trim_trailing()}
    end
  end
end
