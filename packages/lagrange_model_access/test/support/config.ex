defmodule Lagrange.ModelAccess.TestSupport.Config do
  @moduledoc "Overrides one module's application config for the length of a test."

  @doc "Merges `overrides` into `key`'s config for the calling test (`with_config/2`)."
  def put_config(key, overrides) do
    app = config_app(key)
    current = Lagrange.Config.get_env(app, key) || []
    LagrangeTestKit.Config.with_config(app, [{key, Keyword.merge(current, overrides)}])
  end

  defp config_app(key) do
    case Module.split(key) do
      ["Lagrange", "Engine" | _] -> :lagrange_engine
      ["Lagrange", "ModelAccess" | _] -> :lagrange_model_access
      ["Lagrange", "Billing" | _] -> :lagrange_billing
      ["Lagrange", s | _] when s in ["Storage", "Assets"] -> :lagrange_storage
      ["Lagrange" | _] -> :lagrange_platform
      _ -> :axonn
    end
  end
end
