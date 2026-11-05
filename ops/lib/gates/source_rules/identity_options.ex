defmodule Ops.Gates.SourceRules.IdentityOptions do
  @moduledoc """
  A flow's identity options, `conversation` and `capacity` (with
  `holds_tenant_slot?`), have one reader: `Lagrange.Engine.Pipeline.Info`,
  which owns their defaults (`engine/FR-573`). A `get_opt` or `get_entities`
  call naming one of them anywhere else reads the DSL without the default.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @globs ["packages/*/lib/**/*.ex"]
  @reader Lagrange.Engine.Pipeline.Info
  @options [:conversation, :capacity, :holds_tenant_slot?]
  @readers [:get_opt, :get_entities]

  @impl true
  def rules do
    [
      forbids(
        "identity_options_read_through_info",
        @globs,
        &bypassing_reads/1,
        "reads an identity option from the DSL; call `Lagrange.Engine.Pipeline.Info` (`engine/FR-573`)"
      )
    ]
  end

  # The call form, not the text: prose naming the options is not a read, and
  # the reader module's own body is skipped by its name.
  defp bypassing_reads(source) do
    case Code.string_to_quoted(source, columns: false) do
      {:ok, quoted} ->
        quoted
        |> Macro.prewalk([], fn
          {:defmodule, _, [{:__aliases__, _, parts}, _]} = node, acc ->
            if Module.concat(parts) == @reader, do: {:skipped, acc}, else: {node, acc}

          node, acc ->
            if read?(node), do: {node, [line(node) | acc]}, else: {node, acc}
        end)
        |> elem(1)
        |> Enum.reverse()

      {:error, _} ->
        []
    end
  end

  defp read?({{:., _, [_module, reader]}, _, [_dsl, path | rest]}) when reader in @readers,
    do: names_option?(path, rest)

  defp read?({reader, _, [_dsl, path | rest]}) when reader in @readers,
    do: names_option?(path, rest)

  defp read?(_node), do: false

  defp names_option?(path, rest) do
    named = List.wrap(path) ++ Enum.take(rest, 1)
    Enum.any?(named, &(&1 in @options))
  end

  defp line({_, meta, _}), do: meta[:line] || 1
end
