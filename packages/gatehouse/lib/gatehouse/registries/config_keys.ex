defmodule Gatehouse.Registries.ConfigKeys do
  @moduledoc """
  Application config keys of the repository's own apps (`testing/FR-307`):
  a key `config/2` or `config/3` sets that nothing reads fails. A read is a
  literal call through `readers:`, or `use ..., otp_app:` in the module a
  `config/3` keys. A key only a product reads counts once the product's
  checkout is among `products:`; while one is absent, such a key is
  reported unverified. A read nothing sets is a knob the product sets.

  Settings: `files:` (default `config/*.exs` and each package's),
  `sources:` (default each package's `lib/`, `dev/` and `test/support/`),
  `readers:` (modules taking `app, key`, `{module, functions}` whose
  `functions` take `app, key`, or `{module, app}` and
  `{module, app, functions}` taking `key`; default `[Application]`), `external:` (keys dependencies read),
  `apps:` (default the package directory names) and `products:`.
  """
  @behaviour Gatehouse.Registries

  alias Gatehouse.Registries
  alias Gatehouse.Registries.Source

  @reads [:get_env, :fetch_env, :fetch_env!, :compile_env, :compile_env!, :get_all_env]

  @impl true
  def name, do: "config"

  @impl true
  def words, do: {"set", "read"}

  @impl true
  def checks, do: [:unused]

  @impl true
  def declared(context) do
    apps = apps(context)
    external = setting(context, :external, [])
    default = ["config/*.exs" | Enum.map(context.roots, &"#{&1}/config/*.exs")]

    Registries.group(
      for {file, facts} <- Source.files(context.root, setting(context, :files, default)),
          {_, nil, :config, args, line} <- facts.calls,
          {app, keys} <- set(args),
          to_string(app) in apps,
          key <- keys,
          key not in external,
          do: {key(app, key), Registries.at(file, line, context)}
    )
  end

  defp set([app, opts]) when is_atom(app) and is_list(opts), do: [{app, Keyword.keys(opts)}]
  defp set([app, key, _opts]) when is_atom(app) and is_atom(key), do: [{app, [key]}]
  defp set(_args), do: []

  @impl true
  def used(context) do
    apps = apps(context)
    readers = Map.new(setting(context, :readers, [Application]), &reader/1)

    default =
      Enum.flat_map(
        context.roots,
        &["#{&1}/{lib,test_kit,dev}/**/*.ex", "#{&1}/test/support/**/*.ex"]
      )

    products =
      for dir <- setting(context, :products, []),
          glob <- ["lib", "{apps,packages}/*/lib"],
          do: "#{dir}/#{glob}/**/*.ex"

    Registries.group(
      for {file, facts} <-
            Source.files(context.root, setting(context, :sources, default) ++ products),
          call <- facts.calls,
          {app, key} <- read(call, readers),
          app == Source.dynamic() or to_string(app) in apps,
          do: {key, Registries.at(file, elem(call, 4), context)}
    )
  end

  defp reader({module, app, funs}), do: {module, {[app], funs}}
  defp reader({module, funs}) when is_list(funs), do: {module, {[], funs}}
  defp reader({module, app}), do: {module, {[app], @reads}}
  defp reader(module), do: {module, {[], @reads}}

  defp read({scope, nil, :use, [_, opts], _}, _readers) when is_list(opts) do
    case Keyword.get(opts, :otp_app) do
      app when is_atom(app) and app not in [nil, :"$dynamic"] -> [{app, key(app, scope)}]
      _ -> []
    end
  end

  defp read({_, module, fun, args, _}, readers) when is_map_key(readers, module) do
    {prefix, funs} = Map.fetch!(readers, module)
    if fun in funs, do: [keyed(prefix ++ args)], else: []
  end

  defp read(_call, _readers), do: []

  defp keyed([app, [key | _] | _]) when is_atom(key), do: keyed([app, key])

  defp keyed([app, key | _]) when is_atom(app) and is_atom(key) do
    if Source.dynamic() in [app, key], do: {app, :dynamic}, else: {app, key(app, key)}
  end

  defp keyed([app | _]) when is_atom(app), do: {app, :dynamic}
  defp keyed(_args), do: {Source.dynamic(), :dynamic}

  @impl true
  def unverified(context) do
    case Enum.reject(setting(context, :products, []), &File.dir?(Path.join(context.root, &1))) do
      [] -> nil
      missing -> "#{Enum.join(missing, ", ")} not checked out"
    end
  end

  defp key(app, key), do: "#{app}.#{key |> inspect() |> String.trim_leading(":")}"

  defp apps(context),
    do:
      setting(
        context,
        :apps,
        Enum.map(context.roots, &Path.basename/1)
      )
      |> Enum.map(&to_string/1)

  defp setting(context, key, default), do: Keyword.get(context.settings, key, default)
end
