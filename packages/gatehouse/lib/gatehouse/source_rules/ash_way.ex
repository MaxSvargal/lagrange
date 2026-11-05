defmodule Gatehouse.SourceRules.AshWay do
  @moduledoc """
  Raw `Repo`/`Ecto` access and Ash reads filtered in memory, each only in its
  permitted files (`testing/FR-026`). `source_rules:` in `.gatehouse.exs`
  names the `lib:` globs scanned and the `seams:` file whose `raw_ecto` and
  `read_then_filter` rows permit a file.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @repo_reads_nothing [
    :config,
    :in_transaction?,
    :__adapter__,
    :get_dynamic_repo,
    :put_dynamic_repo
  ]

  @in_memory [
    :filter,
    :reject,
    :find,
    :sort,
    :sort_by,
    :count,
    :take,
    :max_by,
    :min_by,
    :any?,
    :all?,
    :uniq_by
  ]

  @impl true
  def rules, do: rules(config())

  @doc "The rules over the `source_rules:` section `config`."
  def rules(config) do
    lib = Keyword.get(config, :lib, [])
    seams = Keyword.get(config, :seams, "the seams file")

    [
      only_in(
        "raw_ecto",
        lib,
        ast(&raw_node?/1),
        seam(config, "raw_ecto"),
        "reaches past Ash to Repo/Ecto; use the Ash spelling, or argue for an entry in #{seams}",
        exact: true
      ),
      only_in(
        "read_then_filter",
        lib,
        ast(&in_memory_node?/1),
        seam(config, "read_then_filter"),
        "filters an Ash read in memory; put the condition in the query, or argue for an entry in #{seams}",
        exact: true
      )
    ]
  end

  @doc "Whether `source` reaches past Ash to `Repo` or `Ecto`."
  def raw?(source), do: ast(&raw_node?/1).(source) != []

  @doc "Whether `source` filters an Ash read in memory."
  def read_then_filter?(source), do: ast(&in_memory_node?/1).(source) != []

  defp raw_node?({:import, _, [{:__aliases__, _, [:Ecto, :Query]} | _]}), do: true

  defp raw_node?({{:., _, [{:__aliases__, _, [:Ecto, :Query]}, _fun]}, _, _}), do: true

  defp raw_node?({{:., _, [{:__aliases__, _, [:Ecto, :Adapters, :SQL]}, fun]}, _, _})
       when fun in [:query, :query!, :stream],
       do: true

  defp raw_node?({{:., _, [{:__aliases__, _, parts}, fun]}, _, _})
       when is_atom(fun) and fun not in @repo_reads_nothing do
    List.last(parts) == :Repo
  end

  defp raw_node?({{:., _, [{{:., _, [{:__aliases__, _, parts}, :repo]}, _, []}, fun]}, _, _})
       when is_atom(fun) and fun not in @repo_reads_nothing do
    List.last(parts) == :Resource
  end

  defp raw_node?(_), do: false

  defp in_memory_node?({:|>, _, [lhs, rhs]}), do: in_memory_call?(rhs) and read?(last_stage(lhs))

  defp in_memory_node?({{:., _, [{:__aliases__, _, [:Enum]}, fun]}, _, [first | _]})
       when fun in @in_memory,
       do: read?(last_stage(first))

  defp in_memory_node?(_), do: false

  defp in_memory_call?({{:., _, [{:__aliases__, _, [:Enum]}, fun]}, _, _}), do: fun in @in_memory
  defp in_memory_call?(_), do: false

  defp last_stage({:|>, _, [_, rhs]}), do: rhs
  defp last_stage(node), do: node

  defp read?({{:., _, [{:__aliases__, _, [:Ash]}, fun]}, _, _}), do: fun in [:read, :read!]

  defp read?({{:., _, [{:__aliases__, _, _}, fun]}, _, _}) when is_atom(fun),
    do: fun |> Atom.to_string() |> String.starts_with?("list_")

  defp read?(_), do: false
end
