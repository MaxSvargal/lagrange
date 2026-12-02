if Code.ensure_loaded?(Gatehouse.SourceRules) do
  defmodule LagrangeTestKit.SourceRules.WorkspaceIo do
    @moduledoc """
    A workspace's files are touched only through `Lagrange.Storage.Backend`
    (`sandbox/FR-1558`, design D3 of keep-a-sandboxs-workspace-on-its-gateway):
    a source file that resolves a workspace path (`workspace_path`,
    `ensure_workspace`, `workspace_for`, `run_path`, `planning_path`,
    `storage_path`, `RunWorkspace.path`) calls no `File.*`, `System.cmd/3` or
    `Port.open/2`, because at a remote home that path is not on this host.

    `source_rules: [workspace_io: [lib:, allowed:]]` in `.gatehouse.exs` names
    the globs scanned, else `source_rules: [lib:]`, and the callers not moved
    yet with why; a permitted file that no longer matches is a finding. The
    seam's own files are never findings.
    """
    @moduledoc tier: :public

    @behaviour Gatehouse.SourceRules

    import Gatehouse.SourceRules

    @seam [
      "packages/lagrange_storage/lib/lagrange/storage/backend/local.ex",
      "packages/lagrange_storage/lib/lagrange/storage/filesystem.ex",
      "packages/lagrange_storage/lib/lagrange/storage/repository.ex"
    ]

    @sources [
      :workspace_path,
      :ensure_workspace,
      :workspace_for,
      :ensure_workspace_for,
      :run_path,
      :planning_path,
      :storage_path
    ]

    @attributes [:spec, :type, :typep, :opaque, :callback, :macrocallback, :doc, :moduledoc]

    @impl true
    def rules, do: rules(config())

    @doc "The rules over the `source_rules:` section `config`."
    def rules(config) do
      own = Keyword.get(config, :workspace_io, [])

      [
        only_in(
          "workspace_io",
          List.wrap(Keyword.get(own, :lib, Keyword.get(config, :lib, "lib/**/*.ex"))),
          &io_lines/1,
          @seam ++ allowed(Keyword.get(own, :allowed, %{})),
          "touches a workspace path with File, System.cmd or Port.open; go through " <>
            "`Lagrange.Storage.Backend`, whose home may be a remote gateway (`sandbox/FR-1558`)",
          exact: Keyword.get(own, :exact, true),
          skip: @seam
        )
      ]
    end

    defp allowed(allowed) when is_map(allowed), do: Map.keys(allowed)
    defp allowed(allowed) when is_list(allowed), do: allowed

    @doc false
    def io_lines(source) do
      case Code.string_to_quoted(source, columns: false) do
        {:ok, quoted} ->
          {_, {resolves?, lines}} = Macro.prewalk(quoted, {false, []}, &visit/2)
          if resolves?, do: lines |> Enum.uniq() |> Enum.sort(), else: []

        {:error, _} ->
          []
      end
    end

    defp visit({:@, _, [{attribute, _, _}]}, acc) when attribute in @attributes, do: {nil, acc}

    defp visit(
           {{:., meta, [{:__aliases__, _, [:File]}, _fun]}, _, args} = node,
           {resolves?, lines}
         )
         when is_list(args),
         do: {node, {resolves?, [meta[:line] | lines]}}

    defp visit(
           {{:., meta, [{:__aliases__, _, [:System]}, :cmd]}, _, _} = node,
           {resolves?, lines}
         ),
         do: {node, {resolves?, [meta[:line] | lines]}}

    defp visit(
           {{:., meta, [{:__aliases__, _, [:Port]}, :open]}, _, _} = node,
           {resolves?, lines}
         ),
         do: {node, {resolves?, [meta[:line] | lines]}}

    defp visit({{:., _, [{:__aliases__, _, parts}, :path]}, _, _} = node, {resolves?, lines})
         when is_list(parts),
         do: {node, {resolves? or List.last(parts) == :RunWorkspace, lines}}

    defp visit({{:., _, [_module, name]}, _, args} = node, {_resolves?, lines})
         when name in @sources and is_list(args),
         do: {node, {true, lines}}

    defp visit({name, _, args} = node, {_resolves?, lines})
         when name in @sources and is_list(args),
         do: {node, {true, lines}}

    defp visit({name, _, context} = node, {_resolves?, lines})
         when name in @sources and is_atom(context),
         do: {node, {true, lines}}

    defp visit(node, acc), do: {node, acc}
  end
end
