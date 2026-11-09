if Code.ensure_loaded?(Gatehouse.SourceRules) do
  defmodule LagrangeTestKit.SourceRules.PlatformReads do
    @moduledoc """
    A product test does not read a platform package's files, through
    `Mix.Project.deps_paths/0` or a `packages/lagrange_` path
    (`testing/FR-1136`). A path in a doc or a comment is prose, not a read.
    `source_rules: [platform_reads: [tests:, allowed:]]` in `.gatehouse.exs`
    names the test globs, else `source_rules: [tests:]`, and the files
    permitted to read with why; a permitted file that no longer reads is a
    finding.
    """
    @moduledoc tier: :public

    @behaviour Gatehouse.SourceRules

    import Gatehouse.SourceRules

    @docs [:moduledoc, :doc, :typedoc, :shortdoc]
    @platform_path "packages/lagrange_"

    @impl true
    def rules, do: rules(config())

    @doc "The rules over the `source_rules:` section `config`."
    def rules(config) do
      own = Keyword.get(config, :platform_reads, [])
      deps_paths = ast(&deps_paths?/1)

      [
        only_in(
          "platform_reads",
          Keyword.get(own, :tests, Keyword.get(config, :tests, [])),
          fn source -> Enum.sort(Enum.uniq(deps_paths.(source) ++ platform_paths(source))) end,
          Keyword.get(own, :allowed, %{}),
          "reads a platform path; test the product through the platform's API, " <>
            "or permit the file with why under `source_rules: [platform_reads: [allowed:]]`",
          exact: true
        )
      ]
    end

    defp deps_paths?({{:., _, [{:__aliases__, _, [:Mix, :Project]}, :deps_paths]}, _, _}),
      do: true

    defp deps_paths?(_node), do: false

    defp platform_paths(source) do
      encoder = &{:ok, {:__block__, &2, [&1]}}

      case Code.string_to_quoted(source, columns: false, literal_encoder: encoder) do
        {:ok, quoted} ->
          {_, lines} = Macro.prewalk(quoted, [], &literal_line/2)
          lines

        {:error, _} ->
          []
      end
    end

    defp literal_line({:@, _, [{doc, _, _}]}, acc) when doc in @docs, do: {nil, acc}

    defp literal_line({:__block__, meta, [text]} = node, acc) when is_binary(text),
      do: {node, platform_line(text, meta, acc)}

    defp literal_line({:<<>>, meta, parts} = node, acc),
      do: {node, Enum.reduce(parts, acc, &platform_line(&1, meta, &2))}

    defp literal_line(node, acc), do: {node, acc}

    defp platform_line(text, meta, acc) when is_binary(text) do
      if String.contains?(text, @platform_path), do: [meta[:line] | acc], else: acc
    end

    defp platform_line(_part, _meta, acc), do: acc
  end
end
