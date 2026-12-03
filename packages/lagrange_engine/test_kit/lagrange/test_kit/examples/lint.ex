if Mix.env() == :test do
  defmodule Lagrange.Examples.Lint do
    @moduledoc """
    The examples lint: every changed declaration has a companion or an
    `untested` reason, and the reasons stay under the app's ceiling
    (`verification/FR-009`).
    """
    use Boundary, top_level?: true, deps: [Lagrange.Resource.Verification]
    @moduledoc tier: :internal

    alias Lagrange.Examples.Info
    alias Lagrange.Resource.Verification

    @type subject :: {module(), atom()}

    @doc """
    Splits `subjects` no companion covers into `missing` keys and `untested`
    `{key, reason}` pairs, in the order given. A companion is a module or
    its `{resource, action}` subject.
    """
    @spec findings([subject()], [module() | subject()]) :: %{
            missing: [String.t()],
            untested: [{String.t(), String.t()}]
          }
    def findings(subjects, companions) do
      covered = MapSet.new(companions, &covers/1)

      {missing, untested} =
        subjects
        |> Enum.reject(&(&1 in covered))
        |> Enum.reduce({[], []}, fn {resource, action} = subject, {missing, untested} ->
          case reason(resource, action) do
            nil -> {[Info.key(subject) | missing], untested}
            reason -> {missing, [{Info.key(subject), reason} | untested]}
          end
        end)

      %{missing: Enum.reverse(missing), untested: Enum.reverse(untested)}
    end

    @doc "The `untested` reasons declared across `resources`."
    @spec untested_count([module()]) :: non_neg_integer()
    def untested_count(resources) do
      resources
      |> Enum.filter(&Verification.Info.verified?/1)
      |> Enum.map(&length(Verification.Info.untested(&1)))
      |> Enum.sum()
    end

    @doc """
    The actions of the verified `resources` defined in `file` whose lines
    meet `lines`; `:all` takes every action.
    """
    @spec changed_subjects([module()], String.t(), [pos_integer()] | :all) :: [subject()]
    def changed_subjects(resources, file, lines) do
      file = Path.expand(file)

      for resource <- resources,
          Verification.Info.verified?(resource),
          source(resource) == file,
          action <- Ash.Resource.Info.actions(resource),
          touched?(action, lines) do
        {resource, action.name}
      end
    end

    @doc "Every action of the verified resources among `resources`."
    @spec all_subjects([module()]) :: [subject()]
    def all_subjects(resources) do
      for resource <- resources,
          Verification.Info.verified?(resource),
          action <- Ash.Resource.Info.actions(resource) do
        {resource, action.name}
      end
    end

    @doc "The new-side line numbers of a `git diff -U0` output."
    @spec diff_lines(String.t()) :: [pos_integer()]
    def diff_lines(diff) do
      ~r/^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@/m
      |> Regex.scan(diff)
      |> Enum.flat_map(fn
        [_, start] -> [String.to_integer(start)]
        [_, start, "0"] -> [String.to_integer(start)]
        [_, start, count] -> lines(String.to_integer(start), String.to_integer(count))
      end)
    end

    @doc "The `for:` subjects of the companions in `sources`, `[{file, source}]`, read without compiling."
    @spec companion_subjects([{String.t(), String.t()}]) :: [subject()]
    def companion_subjects(sources) do
      Enum.flat_map(sources, fn {file, source} ->
        case Code.string_to_quoted(source, file: file) do
          {:ok, ast} -> subjects_in(ast)
          {:error, _} -> []
        end
      end)
    end

    defp covers(companion) when is_atom(companion), do: Info.subject(companion)
    defp covers(subject), do: subject

    defp reason(resource, action) do
      if Code.ensure_loaded?(resource) and Verification.Info.verified?(resource),
        do: Verification.Info.untested(resource, action)
    end

    defp source(resource), do: resource.module_info(:compile)[:source] |> to_string()

    defp touched?(_action, :all), do: true

    defp touched?(action, lines) do
      case Spark.Dsl.Entity.anno(action) do
        nil ->
          false

        anno ->
          first = Keyword.get(anno, :location) |> line()
          last = anno |> Keyword.get(:end_location, first) |> line()
          Enum.any?(lines, &(&1 in first..last//1))
      end
    end

    defp line({line, _column}), do: line
    defp line(line) when is_integer(line), do: line

    defp lines(start, count), do: Enum.to_list(start..(start + count - 1)//1)

    defp subjects_in(ast) do
      aliases = aliases(ast)

      {_ast, subjects} =
        Macro.prewalk(ast, [], fn
          {:use, _, [{:__aliases__, _, [:Lagrange, :Examples]}, opts]} = node, acc
          when is_list(opts) ->
            case Keyword.get(opts, :for) do
              {{:__aliases__, _, parts}, action} when is_atom(action) ->
                {node, [{expand(parts, aliases), action} | acc]}

              _ ->
                {node, acc}
            end

          node, acc ->
            {node, acc}
        end)

      Enum.reverse(subjects)
    end

    defp aliases(ast) do
      {_ast, aliases} =
        Macro.prewalk(ast, %{}, fn
          {:alias, _, [{:__aliases__, _, parts}]} = node, acc ->
            {node, Map.put(acc, List.last(parts), parts)}

          {:alias, _, [{:__aliases__, _, parts}, [as: {:__aliases__, _, [as]}]]} = node, acc ->
            {node, Map.put(acc, as, parts)}

          node, acc ->
            {node, acc}
        end)

      aliases
    end

    defp expand([head | tail], aliases), do: Module.concat(Map.get(aliases, head, [head]) ++ tail)
  end
end
