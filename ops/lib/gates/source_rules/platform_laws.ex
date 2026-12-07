defmodule Ops.Gates.SourceRules.PlatformLaws do
  @moduledoc """
  A package under `packages/*` that names `ash_domains` keeps those domains under the kit's derived
  suites and laws (`testing/FR-1637`). Its `config :lagrange_test_kit, LagrangeTestKit` in
  `config/config.exs` or `config/test.exs` may say `derived: false`, or `domains: [except: [...]]`,
  only with a `reason:`; without one the rule names the package, the domain and the config line. With
  a reason the finding becomes a reported line (`report: true`) that quotes it.

  The rule reads the files as text and syntax, and compiles nothing.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [rule: 2, files: 2]

  @configs ["config/config.exs", "config/test.exs"]

  @impl true
  def rules, do: [rule("platform_laws", &check/1)]

  defp check(root) do
    for mix <- files(root, "packages/*/mix.exs"),
        package = Path.dirname(mix),
        domains = domains(root, package),
        domains != [],
        config <- @configs,
        file = Path.join(package, config),
        File.regular?(Path.join(root, file)),
        finding <- file_findings(root, file, package, domains),
        do: finding
  end

  # The domains the package's `mix.exs` or config name under `ash_domains:`.
  defp domains(root, package) do
    for rel <- ["mix.exs" | @configs],
        path = Path.join([root, package, rel]),
        File.regular?(path),
        [_, list] <- Regex.scan(~r/ash_domains:\s*\[(.*?)\]/s, File.read!(path)),
        [name] <- Regex.scan(~r/[A-Z][\w]*(?:\.[A-Z][\w]*)*/, list),
        uniq: true,
        do: name
  end

  defp file_findings(root, file, package, domains) do
    text = File.read!(Path.join(root, file))

    case Code.string_to_quoted(text, columns: false) do
      {:ok, ast} ->
        lines = String.split(text, "\n")

        for {line, opts} <- kit_configs(ast),
            finding <- entry_findings(file, package, domains, lines, line, opts),
            do: finding

      {:error, _} ->
        []
    end
  end

  # `{line, keyword AST}` of each `config :lagrange_test_kit, LagrangeTestKit, opts`.
  defp kit_configs(ast) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {:config, meta, [:lagrange_test_kit, {:__aliases__, _, [:LagrangeTestKit]}, opts]} = node,
        acc
        when is_list(opts) ->
          {node, [{meta[:line], opts} | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp entry_findings(file, package, domains, lines, line, opts) do
    reason = reason(opts) || reason(opts[:domains])

    dropped =
      cond do
        opts[:derived] == false -> {"derived: false", "derived:", domains}
        dropped = except(opts[:domains]) -> {"domains: [except: ...]", "domains:", dropped}
        true -> nil
      end

    case dropped do
      nil -> []
      {what, key, names} -> report(file, package, names, what, at(lines, line, key), reason)
    end
  end

  defp report(file, package, names, what, line, reason) when is_binary(reason) do
    [
      %{
        file: file,
        line: line,
        report: true,
        message:
          "#{package}: #{what} for #{Enum.join(names, ", ")} (reason: #{reason}) (`testing/FR-1637`)"
      }
    ]
  end

  defp report(file, package, names, what, line, _reason) do
    for name <- names,
        do: %{
          file: file,
          line: line,
          message:
            "#{package}: #{name} is dropped from the derived suites by #{what} with no `reason:`; " <>
              "keep it mounted or give the reason (`testing/FR-1637`)"
        }
  end

  defp reason(opts) when is_list(opts) do
    case Keyword.keyword?(opts) && opts[:reason] do
      reason when is_binary(reason) and reason != "" -> reason
      _ -> nil
    end
  end

  defp reason(_), do: nil

  defp except(opts) when is_list(opts) do
    if Keyword.keyword?(opts) and is_list(opts[:except]) do
      for {:__aliases__, _, parts} <- opts[:except], do: Enum.join(parts, ".")
    end
  end

  defp except(_), do: nil

  # The line of `key` at or after the config call, else the call's own line.
  defp at(lines, line, key) do
    lines
    |> Enum.with_index(1)
    |> Enum.find_value(line, fn {text, number} ->
      if number >= line and String.contains?(text, key), do: number
    end)
  end
end
