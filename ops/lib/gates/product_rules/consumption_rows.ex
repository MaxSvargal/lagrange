defmodule Ops.Gates.ProductRules.ConsumptionRows do
  @moduledoc """
  Every module under `lib/` that writes a consumption record names its
  `backend_kind:` as a row of `Lagrange.ModelAccess.Backend`'s table, either
  `Backend.recorded_as(:row)` or a literal backend some row records as
  (`model-access/FR-052`). The table is loaded from the compiled build.
  """

  @compile {:no_warn_undefined, Lagrange.ModelAccess.Backend}

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [files: 2, rule: 2]

  @backend Lagrange.ModelAccess.Backend

  @impl true
  def rules, do: [rule("consumption_rows", &consumption_rows/1)]

  @doc "The findings of `consumption_rows` over `root`."
  def consumption_rows(root) do
    case table(root) do
      :error ->
        [
          %{
            file: "_build",
            line: nil,
            message: "#{inspect(@backend)} is not compiled; compile first"
          }
        ]

      {rows, backends} ->
        for {file, line, expression} <- writers(root),
            message = finding(expression, rows, backends),
            do: %{file: file, line: line, message: message}
    end
  end

  defp table(root) do
    env = if Code.ensure_loaded?(Mix), do: Mix.env(), else: :dev

    for ebin <- Path.wildcard(Path.join(root, "_build/#{env}/lib/*/ebin")),
        do: Code.prepend_path(ebin)

    if Code.ensure_loaded?(@backend),
      do:
        {Enum.map(@backend.rows(), &to_string/1),
         Enum.map(@backend.recorded_backends(), &to_string/1)},
      else: :error
  end

  @doc "Every `backend_kind:` expression in the apps' and packages' `lib/` as `{file, line, expression}`."
  def writers(root) do
    for rel <- files(root, Ops.Gates.SourceRules.lib()),
        {text, index} <-
          root |> Path.join(rel) |> File.read!() |> String.split("\n") |> Enum.with_index(1),
        [expression] <- Regex.scan(~r/backend_kind:\s*([^,\n}]+)/, text, capture: :all_but_first),
        do: {rel, index, String.trim(expression)}
  end

  defp finding(expression, rows, backends) do
    case Regex.run(~r/^(?:Backend\.recorded_as\(:(\w+)\)|:(\w+))$/, expression) do
      [_whole, row] ->
        if row not in rows, do: "records as #{row}, which is not a row of the table"

      [_whole, "", backend] ->
        if backend not in backends, do: "records #{backend}, which no row of the table declares"

      nil ->
        "names its backend as `#{expression}`, which the table cannot check"
    end
  end
end
