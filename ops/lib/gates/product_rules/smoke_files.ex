defmodule Ops.Gates.ProductRules.SmokeFiles do
  @moduledoc """
  Every smoke file holds journeys and nothing else (`verification/FR-061`).
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @smoke "apps/axonn_web/test/axonn_web/journeys/*_smoke_test.exs"

  @impl true
  def rules, do: [rule("smoke_files_hold_journeys", &check/1)]

  @doc "The findings of `smoke_files_hold_journeys` over `root`."
  def check(root) do
    case files(root, @smoke) do
      [] ->
        [%{file: @smoke, line: nil, message: "no smoke file"}]

      found ->
        for rel <- found,
            message <- read(File.read!(Path.join(root, rel))),
            do: %{file: rel, line: nil, message: message}
    end
  end

  defp read(source) do
    ast = Code.string_to_quoted!(source)

    {_, findings} =
      Macro.prewalk(ast, [], fn
        {:import, _, [{:__aliases__, _, [:PhoenixTest, :Playwright | _]} | _]} = node, acc ->
          {node, ["imports PhoenixTest.Playwright" | acc]}

        {def, _, [head | _]} = node, acc when def in [:def, :defp, :defmacro, :defmacrop] ->
          {node, ["defines #{def} #{Macro.to_string(head) |> String.slice(0, 60)}" | acc]}

        node, acc ->
          {node, acc}
      end)

    journeys? =
      ast
      |> Macro.prewalk(false, fn
        {:journey, _, [_name, opts | _]} = node, _acc when is_list(opts) ->
          {node, Keyword.get(opts, :smoke) == true}

        node, acc ->
          {node, acc}
      end)
      |> elem(1)

    findings = Enum.reverse(findings)
    if journeys?, do: findings, else: ["declares no smoke journey" | findings]
  end
end
