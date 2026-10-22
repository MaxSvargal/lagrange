defmodule Axonn.ModelAccess.TestSupport.Config do
  @moduledoc "Overrides one module's application config for the length of a test."

  @doc "Merges `overrides` into `key`'s config for the calling test (`with_config/2`)."
  def put_config(key, overrides) do
    app = config_app(key)
    current = Axonn.Config.get_env(app, key) || []
    AxonnTestKit.Config.with_config(app, [{key, Keyword.merge(current, overrides)}])
  end

  defp config_app(key) do
    case Module.split(key) do
      ["Axonn", "Engine" | _] -> :axonn_engine
      ["Axonn", "ModelAccess" | _] -> :axonn_model_access
      _ -> :axonn
    end
  end
end
