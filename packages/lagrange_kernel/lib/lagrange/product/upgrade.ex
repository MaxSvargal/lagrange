if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade do
    @moduledoc """
    What a package's `<package>.upgrade <from> <to>` task applies to a product
    (`platform/FR-075`): each step keyed to the framework commit that made its
    change, run when the commit lies between the two refs. A ref git cannot
    place counts as between, since every step changes nothing on a product it
    already holds.
    """

    alias Sourceror.Zipper

    @doc """
    Applies each `{commit, step}` whose commit `to` holds and `from` does not,
    as the framework `checkout` (default `deps/lagrange`) places them.
    """
    @spec run(
            Igniter.t(),
            String.t(),
            String.t(),
            [{String.t(), (Igniter.t() -> Igniter.t())}],
            Path.t() | nil
          ) ::
            Igniter.t()
    def run(igniter, from, to, steps, checkout \\ nil) do
      igniter = include_sources(igniter)
      checkout = checkout || "deps/lagrange"

      for {commit, step} <- steps,
          ancestor?(checkout, commit, from) != true,
          ancestor?(checkout, commit, to) != false,
          reduce: igniter do
        igniter -> step.(igniter)
      end
    end

    @doc false
    @spec rename(Igniter.t(), [{module(), module()}]) :: Igniter.t()
    def rename(igniter, pairs),
      do:
        Enum.reduce(pairs, igniter, fn {old, new}, acc ->
          Igniter.Refactors.Rename.rename_module(acc, old, new)
        end)

    @host_variables ~w(ROOT RELEASE PRODUCT_ENV ASSET_APPS DEPLOY_MARKER KEEP_RELEASES KEEP_STAGED
                       SLOT_ENV HEALTH_WINDOW EDGE_SETTLE EDGE_ASK SYSTEMCTL JOURNALCTL SLOT_HEALTH
                       CGROUP_ROOT SELF_CGROUP DEPLOY_LOCK DEPLOY_LOG DEPLOY_OUTCOME ACCOUNTS_ENV
                       BUILD_DIR GATEWAY_ROOT PLAYBOOK PIN_FILE REPO_ROOT HOST_ANSIBLE ADMIN_USER
                       READY_PORTS READY_TRIES)
    @frozen "(?!DB_|AI_|SECRET_KEY_BASE|PREVIEW_FRAME_ANCESTORS)"
    @old_names [
      {~r{^services\.env$}, [{~r/^AXONN_#{@frozen}/m, "LAGRANGE_"}]},
      {~r{^ops/host/[^/]+\.env$},
       [{~r/^((?:export\s+)?)AXONN_(#{Enum.join(@host_variables, "|")})=/m, "\\1LAGRANGE_\\2="}]},
      {~r{^mix\.exs$}, [{~r/\bAXONN_RELEASE_COMMIT\b/, "LAGRANGE_RELEASE_COMMIT"}]},
      {~r{^ops/caddy/Caddyfile$},
       [{~r/\bAXONN_(ASK_\w+|\w+_UPSTREAM|TLS_ISSUER|BASE_DOMAIN)\b/, "LAGRANGE_\\1"}]},
      {~r{^ops/ansible/.+\.ya?ml$},
       [
         {~r/\baxonn_slot_table\b/, "lagrange_default_slot_table"},
         {~r/^(\s*(?:-\s+)?)axonn_(\w+):/m, "\\1lagrange_\\2:"},
         {~r/\{\{[^}]*\}\}/, &__MODULE__.lagrange_variables/1}
       ]}
    ]

    @doc false
    @spec rename_old_names(Igniter.t()) :: Igniter.t()
    def rename_old_names(igniter) do
      for path <- candidates(igniter),
          {pattern, rewrites} <- @old_names,
          Regex.match?(pattern, path),
          reduce: igniter do
        igniter ->
          Igniter.update_file(igniter, path, fn source ->
            Rewrite.Source.update(source, :content, &rewrite(&1, rewrites))
          end)
      end
    end

    @doc false
    def lagrange_variables(expression),
      do: Regex.replace(~r/\baxonn_(\w+)/, expression, "lagrange_\\1")

    defp rewrite(content, rewrites) do
      Enum.reduce(rewrites, content, fn {pattern, replacement}, content ->
        Regex.replace(pattern, content, replacement)
      end)
    end

    defp candidates(igniter) do
      if igniter.assigns[:test_mode?],
        do: igniter.assigns[:test_files] |> Map.keys() |> Enum.sort(),
        else:
          Enum.flat_map(
            ~w(services.env mix.exs ops/host/*.env ops/caddy/Caddyfile ops/ansible/**/*.{yml,yaml}),
            &Path.wildcard/1
          )
    end

    @doc """
    Moves each of `keys` from `:lagrange_platform` to `app` wherever the two
    stand side by side: `config`, `Application.*_env` and tuples naming the
    key's place, and a `config :lagrange_platform` list holding moved keys only.
    """
    @spec move_config(Igniter.t(), [module() | atom()], atom()) :: Igniter.t()
    def move_config(igniter, keys, app) do
      names = MapSet.new(keys, &inspect/1)
      update_sources(igniter, &Zipper.update(&1, fn node -> move(node, names, app) end))
    end

    @doc false
    @spec remove_config(Igniter.t(), atom()) :: Igniter.t()
    def remove_config(igniter, key), do: update_sources(igniter, &drop_key(&1, key))

    defp ancestor?(checkout, commit, ref) do
      case System.cmd("git", ["-C", checkout, "merge-base", "--is-ancestor", commit, ref],
             stderr_to_stdout: true
           ) do
        {_out, 0} -> true
        {_out, 1} -> false
        _unknown -> nil
      end
    end

    defp include_sources(igniter) do
      for app <- Map.values(Mix.Project.apps_paths() || %{}),
          reduce: Igniter.include_all_elixir_files(igniter) do
        igniter ->
          Igniter.include_glob(igniter, Path.join(app, "{lib,test,config}/**/*.{ex,exs}"))
      end
    end

    defp update_sources(igniter, visit) do
      igniter = include_sources(igniter)

      for source <- Rewrite.sources(igniter.rewrite),
          path = Rewrite.Source.get(source, :path),
          String.ends_with?(path, [".ex", ".exs"]),
          reduce: igniter do
        igniter -> Igniter.update_elixir_file(igniter, path, &{:ok, Zipper.traverse(&1, visit)})
      end
    end

    defp move({:__block__, meta, [{left, right}]}, names, app),
      do: {:__block__, meta, [List.to_tuple(moved([left, right], names, app))]}

    defp move({form, meta, args}, names, app) when is_list(args),
      do: {form, meta, moved(args, names, app)}

    defp move(node, _names, _app), do: node

    defp moved([{:__block__, meta, [:lagrange_platform]}, key | rest], names, app) do
      if moved_key?(key, names),
        do: [{:__block__, meta, [app]}, key | rest],
        else: [{:__block__, meta, [:lagrange_platform]} | moved([key | rest], names, app)]
    end

    defp moved([node | rest], names, app), do: [node | moved(rest, names, app)]
    defp moved([], _names, _app), do: []

    defp moved_key?([_ | _] = pairs, names),
      do:
        Enum.all?(pairs, &match?({_key, _value}, &1)) and
          Enum.all?(pairs, &moved_key?(elem(&1, 0), names))

    defp moved_key?(key, names), do: MapSet.member?(names, name(key))

    defp name({:__aliases__, _meta, parts}), do: Enum.map_join(parts, ".", &Atom.to_string/1)
    defp name({:__block__, _meta, [key]}) when is_atom(key), do: inspect(key)
    defp name(_node), do: nil

    defp drop_key(
           %Zipper{
             node:
               {:config, _, [{:__block__, _, [:lagrange_platform]}, {:__block__, _, [key]}, _]}
           } = zipper,
           key
         ),
         do: Zipper.remove(zipper)

    defp drop_key(
           %Zipper{node: {:config, meta, [{:__block__, _, [:lagrange_platform]} = app, pairs]}} =
             zipper,
           key
         ) do
      case pairs do
        [_ | _] ->
          case Enum.reject(pairs, &match?({{:__block__, _, [^key]}, _}, &1)) do
            ^pairs -> zipper
            [] -> Zipper.remove(zipper)
            kept -> Zipper.replace(zipper, {:config, meta, [app, kept]})
          end

        _other ->
          zipper
      end
    end

    defp drop_key(zipper, _key), do: zipper
  end
end
