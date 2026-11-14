defmodule LagrangeApp.Release do
  @moduledoc """
  What a product's release commands share (`deployment/FR-390`): starting
  the product for a one-off command with no queue, plugin, cron or server.
  """
  @moduledoc tier: :public

  @doc """
  Loads `app` and, unless it is already started, merges Oban
  `testing: :manual` and endpoint `server: false` over its settings, then
  starts it and its dependencies. `opts`: `oban:` the Oban config keys
  (`[Oban]`), `endpoints:` the endpoint keys (each key of `app` whose module
  name ends in `Endpoint`), `overrides:` more `{key, keyword}` merged the same way.
  """
  @spec start_offline(atom(), keyword()) :: {:ok, [atom()]} | {:error, term()}
  def start_offline(app, opts \\ []) do
    _loaded = Application.load(app)

    if not List.keymember?(Application.started_applications(), app, 0) do
      env = Application.get_all_env(app)
      Application.put_all_env([{app, offline(env, settings(env, opts))}])
    end

    Application.ensure_all_started(app)
  end

  defp settings(env, opts) do
    oban = for key <- Keyword.get(opts, :oban, [Oban]), do: {key, [testing: :manual]}

    endpoints =
      for key <- Keyword.get_lazy(opts, :endpoints, fn -> endpoints(env) end),
          do: {key, [server: false]}

    oban ++ endpoints ++ Keyword.get(opts, :overrides, [])
  end

  defp endpoints(env) do
    for {key, _value} <- env,
        is_atom(key),
        String.ends_with?(Atom.to_string(key), "Endpoint"),
        do: key
  end

  defp offline(env, settings) do
    Enum.reduce(settings, env, fn {key, offline}, env ->
      case Keyword.fetch(env, key) do
        {:ok, own} when is_list(own) -> Keyword.put(env, key, Keyword.merge(own, offline))
        _absent -> env
      end
    end)
  end
end
