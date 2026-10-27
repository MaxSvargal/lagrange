defmodule LagrangeWebKit.Routes do
  @moduledoc """
  The router the kit's `~p` paths verify against: the product's router, named
  by `config :axonn_web, LagrangeWeb, router: ...`. The kit compiles before the
  product, so a path is checked only once that router is loaded;
  `verify!/1` checks a kit module's paths against it then.
  """

  @doc false
  def verified_route?(plug_opts, segments) do
    case router() do
      nil -> true
      router -> router.verified_route?(plug_opts, segments)
    end
  end

  @doc "Checks `module`'s `~p` paths against the product's router, warning on each it lacks."
  @spec verify!(module()) :: :ok
  def verify!(module) do
    if Code.ensure_loaded?(module) and function_exported?(module, :__phoenix_verify_routes__, 1),
      do: module.__phoenix_verify_routes__(module)

    :ok
  end

  defp router do
    router = Application.get_env(:axonn_web, LagrangeWeb, [])[:router]
    if router && Code.ensure_loaded?(router), do: router
  end
end
