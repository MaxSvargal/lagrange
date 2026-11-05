defmodule LagrangeApp.LastGoodBuild do
  @moduledoc """
  A `Phoenix.CodeReloader` reloader that keeps serving the last build that
  compiled: a failed recompile writes its output to the log
  and lets the request through to the modules already loaded.
  """
  @moduledoc tier: :public

  @compile {:no_warn_undefined, [Phoenix.CodeReloader]}

  @doc "Plugged as `plug Phoenix.CodeReloader, reloader: &LagrangeApp.LastGoodBuild.reload/2`."
  @spec reload(module(), keyword()) :: :ok
  def reload(endpoint, opts) do
    inner = Keyword.get(opts, :reloader, &Phoenix.CodeReloader.reload/2)

    case inner.(endpoint, Keyword.delete(opts, :reloader)) do
      :ok ->
        :ok

      {:error, output} ->
        IO.write(output)
        :ok
    end
  end
end
