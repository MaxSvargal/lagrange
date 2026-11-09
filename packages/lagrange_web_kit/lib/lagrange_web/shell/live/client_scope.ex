defmodule LagrangeWeb.Shell.Live.ClientScope do
  @moduledoc """
  the ids that scope the display state the browser keeps,
  and the first-paint script that reads it before the stylesheet loads.
  """
  @moduledoc tier: :public
  import Phoenix.Component, only: [assign: 3]

  @boot "priv/static/assets/js/client-state-boot.js"

  @doc "Assigns `:client_scope`, the person and workspace the browser keys choices by."
  @spec assign(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def assign(socket) do
    scope = socket.assigns.scope
    assign(socket, :client_scope, %{user: user_id(scope.actor), project: tenant_id(scope)})
  end

  @doc "The `data-client-*` attributes for an element that carries the scope."
  @spec attributes(map()) :: [{String.t(), String.t()}]
  def attributes(%{client_scope: %{user: user, project: project}}),
    do: [{"data-client-scope-user", user}, {"data-client-scope-project", project}]

  def attributes(_assigns), do: []

  @doc "The open project's id, which scopes the code tree's folds; `nil` on the landing."
  @spec project_id(map()) :: String.t() | nil
  def project_id(%{project: %{project: %{id: id}}}), do: id
  def project_id(_assigns), do: nil

  @doc "The first-paint script the endpoint's application built, or `\"\"` before the assets are built."
  @spec boot_script() :: String.t()
  def boot_script, do: elem(boot(), 0)

  @doc "The `script-src` hash of `boot_script/0` (`web-shell/FR-434`)."
  @spec boot_hash() :: String.t()
  def boot_hash, do: elem(boot(), 1)

  @unbuilt {"", LagrangeWebKit.CSP.hash("")}

  defp boot do
    endpoint = Application.fetch_env!(:lagrange_web_kit, :endpoint)
    path = Application.app_dir(endpoint.config(:otp_app), @boot)

    case File.stat(path) do
      {:ok, %{mtime: mtime, size: size}} -> cached(path, {mtime, size})
      {:error, _absent} -> @unbuilt
    end
  end

  defp cached(path, version) do
    case :persistent_term.get({__MODULE__, :boot}, nil) do
      {^version, script, hash} ->
        {script, hash}

      _stale ->
        script = File.read!(path)
        hash = LagrangeWebKit.CSP.hash(script)
        :persistent_term.put({__MODULE__, :boot}, {version, script, hash})
        {script, hash}
    end
  end

  defp tenant_id(%{tenant: %{id: id}}), do: id

  defp user_id(%{id: id}), do: id
  defp user_id(_anonymous), do: "anonymous"
end
