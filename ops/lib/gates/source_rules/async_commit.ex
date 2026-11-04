defmodule Ops.Gates.SourceRules.AsyncCommit do
  @moduledoc """
  A test module that commits past the sandbox is not async (`testing/FR-926`):
  every reader across tenants sees its rows, and the test that fails is another
  one. The `async_commit` seam names the file that proves `testing/FR-083`.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules
  import Ops.Gates.SourceRules, only: [seam: 1]

  @rule "async_commit"
  @globs ["packages/*/test/**/*_test.exs", "ops/test/**/*_test.exs"]
  @helpers [:committing_tenant, :committing_jobs, :unboxed_run]
  @message "is `async: true` and commits past the sandbox: make it `async: false` with a " <>
             "`# Sync: shared_sandbox` line (`testing/FR-926`)"

  @impl true
  def rules, do: [rule(@rule, &check/1)]

  defp check(root) do
    permitted = seam(@rule)

    for rel <- files(root, @globs),
        not is_map_key(permitted, rel),
        source = File.read!(Path.join(root, rel)),
        String.contains?(source, "async: true"),
        {name, line} <- offenders(source) do
      %{file: rel, line: line, message: "#{name} #{@message}"}
    end
  end

  defp offenders(source) do
    {_quoted, modules} =
      source
      |> Code.string_to_quoted!(columns: false)
      |> Macro.prewalk([], fn
        {:defmodule, meta, [{:__aliases__, _, name}, [do: body]]} = node, modules ->
          {node, [{Enum.join(name, "."), meta[:line], own(body)} | modules]}

        node, modules ->
          {node, modules}
      end)

    for {name, line, nodes} <- modules,
        Enum.any?(nodes, &async?/1),
        Enum.any?(nodes, &commits?/1),
        do: {name, line}
  end

  defp own(body) do
    {_body, nodes} =
      Macro.prewalk(body, [], fn
        {:defmodule, _, _}, nodes -> {nil, nodes}
        node, nodes -> {node, [node | nodes]}
      end)

    nodes
  end

  defp async?({:use, _, [_, opts]}) when is_list(opts), do: opts[:async] == true
  defp async?(_node), do: false

  defp commits?({:@, _, [{tag, _, [:committing]}]}) when tag in [:moduletag, :tag], do: true
  defp commits?({helper, _, args}) when helper in @helpers and is_list(args), do: true

  defp commits?({{:., _, [target, function]}, _, args}) when is_list(args) do
    function in @helpers or (sandbox?(target) and commits_with?(function, args))
  end

  defp commits?(_node), do: false

  defp sandbox?({:__aliases__, _, name}), do: List.last(name) == :Sandbox
  defp sandbox?(_target), do: false

  defp commits_with?(:mode, [_repo, :auto]), do: true
  defp commits_with?(:mode, [_repo, {:shared, _owner}]), do: true
  defp commits_with?(:checkout, [_repo, opts]) when is_list(opts), do: opts[:sandbox] == false
  defp commits_with?(_function, _args), do: false
end
