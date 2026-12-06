defmodule Ops.CiYaml do
  @moduledoc "Reads a GitLab CI file whose `!reference` tags the YAML reader does not know."

  @reference ~r/!reference\s*\[([^\]]*)\]/

  @doc "The file as a map, each `!reference [job, key]` read as `%{\"reference\" => [job, key]}`."
  @spec read!(Path.t()) :: map()
  def read!(path) do
    path
    |> File.read!()
    |> String.replace(@reference, ~S|{reference: [\1]}|)
    |> YamlElixir.read_from_string!()
  end

  @doc "`list` with each reference replaced by the items it names in `jobs`."
  @spec expand([term()], map()) :: [term()]
  def expand(list, jobs) do
    Enum.flat_map(List.wrap(list), fn
      %{"reference" => [job, key]} -> expand(get_in(jobs, [job, key]), jobs)
      item -> [item]
    end)
  end
end
