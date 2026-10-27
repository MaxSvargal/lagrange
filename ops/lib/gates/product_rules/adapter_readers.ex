defmodule Ops.Gates.ProductRules.AdapterReaders do
  @moduledoc "Outside the delegated-CLI driver, the adapter is read only at the sites `model-access/move-what-is-not-the-cli-out-of-the-cli/S4` names (`testing/FR-026`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules
  import Ops.Gates.SourceRules, only: [lib: 0]

  @adapter_parts [
    [:Lagrange, :ModelAccess, :Cli, :Args],
    [:Lagrange, :ModelAccess, :Cli, :Env],
    [:Lagrange, :ModelAccess, :Cli, :Launch],
    [:Lagrange, :ModelAccess, :Cli, :Provenance]
  ]

  @driver_paths [
    "packages/lagrange_model_access/lib/lagrange/model_access/cli.ex",
    "packages/lagrange_model_access/lib/lagrange/model_access/cli/stream.ex",
    "packages/lagrange_model_access/lib/lagrange/model_access/backend.ex"
  ]

  @adapter_tree "packages/lagrange_model_access/lib/lagrange/model_access/cli/"
  @engine_harness "packages/lagrange_model_access/lib/lagrange/model_access/engine_harness.ex"
  @permitted [
    {"packages/lagrange_model_access/lib/lagrange/model_access/supervisor.ex", :warm, 0},
    {@engine_harness, :host_cli_version_meets_floor?, 0},
    {@engine_harness, :host_cli_version, 0},
    {@engine_harness, :minimum_version, 0},
    {@engine_harness, :command, 0},
    {@engine_harness, :child_reported_version, 1},
    {@engine_harness, :executable_evidence, 0}
  ]

  @impl true
  def rules do
    [
      rule("adapter_readers", fn root ->
        scanned = files(root, lib())
        found = readers(root, scanned)

        extra =
          for {path, fun, arity} = site <- found,
              site not in @permitted,
              do: %{
                file: path,
                line: nil,
                message:
                  "reads the delegated-CLI adapter (#{fun}/#{arity}) at a site S4 does not permit; move the concept out of the adapter, or widen S4 through an SCR"
              }

        missing =
          for {path, fun, arity} = site <- @permitted,
              site not in found,
              do: %{
                file: path,
                line: nil,
                message:
                  "S4 permits a read of #{fun}/#{arity} here that no longer exists; drop it from the list"
              }

        driver = Enum.flat_map(@driver_paths, &calls(root, &1))

        vacuous =
          if length(driver) < 10 or length(scanned) <= 100,
            do: [
              %{
                file: hd(@driver_paths),
                line: nil,
                message:
                  "the scan found #{length(driver)} driver calls over #{length(scanned)} files; it is reading nothing"
              }
            ],
            else: []

        extra ++ missing ++ vacuous
      end)
    ]
  end

  defp readers(root, scanned) do
    for path <- scanned,
        not String.starts_with?(path, @adapter_tree),
        path not in @driver_paths,
        {fun, arity} <- calls(root, path),
        uniq: true,
        do: {path, fun, arity}
  end

  defp calls(root, path), do: lines(root, path, "adapter_readers", &calls/1)

  @doc "The adapter functions `source` calls, as `{name, arity}`; prose is not a call."
  def calls(source) do
    case Code.string_to_quoted(source) do
      {:ok, ast} -> calls_in(ast)
      {:error, _} -> []
    end
  end

  defp calls_in(ast) do
    local_names = adapter_alias_names(ast)

    {_ast, calls} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, parts}, fun]}, _, args} = node, acc ->
          if adapter?(parts, local_names) do
            {node, [{fun, length(args)} | acc]}
          else
            {node, acc}
          end

        {:&, _, [{:/, _, [{{:., _, [{:__aliases__, _, parts}, fun]}, _, []}, arity]}]} = node, acc
        when is_integer(arity) ->
          if adapter?(parts, local_names) do
            {node, [{fun, arity} | acc]}
          else
            {node, acc}
          end

        node, acc ->
          {node, acc}
      end)

    calls
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.map(fn {fun, arities} -> {fun, Enum.max(arities)} end)
    |> Enum.sort()
  end

  defp adapter_alias_names(ast) do
    {_ast, names} =
      Macro.prewalk(ast, [], fn
        {:alias, _, [{:__aliases__, _, parts} | rest]} = node, acc ->
          if parts in @adapter_parts do
            {node, [alias_local_name(parts, rest) | acc]}
          else
            {node, acc}
          end

        node, acc ->
          {node, acc}
      end)

    names
  end

  defp alias_local_name(_parts, [[{:as, {:__aliases__, _, as_parts}}]]), do: List.last(as_parts)
  defp alias_local_name(parts, _rest), do: List.last(parts)

  defp adapter?([single], local_names), do: single in local_names
  defp adapter?(parts, _local_names), do: parts in @adapter_parts
end
