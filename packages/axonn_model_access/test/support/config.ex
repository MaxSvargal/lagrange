defmodule Axonn.ModelAccess.TestSupport.Config do
  @moduledoc "Overrides one module's application config for the length of a test."

  import ExUnit.Callbacks, only: [on_exit: 1]

  @doc "Merges `overrides` into `key`'s config and restores the previous value on exit."
  def put_config(key, overrides) do
    app = config_app(key)
    previous = Axonn.Config.get_env(app, key)

    Application.put_env(app, key, Keyword.merge(previous || [], overrides))

    on_exit(fn ->
      case previous do
        nil -> Application.delete_env(app, key)
        config -> Application.put_env(app, key, config)
      end
    end)
  end

  defp config_app(key) do
    case Module.split(key) do
      ["Axonn", "Engine" | _] -> :axonn_engine
      ["Axonn", "ModelAccess" | _] -> :axonn_model_access
      _ -> :axonn
    end
  end
end
