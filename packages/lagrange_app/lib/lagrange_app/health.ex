defmodule LagrangeApp.Health do
  @moduledoc """
  The health contract of a served product (`deployment/FR-392`): one answer
  for the `/healthz` plug and for an expression that runs without a request.
  """
  @moduledoc tier: :public

  @typedoc "The JSON body of an answer: `status` and, on an error, `reason`."
  @type body :: %{required(:status) => String.t(), optional(atom()) => term()}

  @doc """
  `{200, %{status: "ok"}}` when `repo` answers a query and has no pending
  migration, else `{503, %{status: "error", reason: reason}}` with `reason`
  `"database_unreachable"`, `"migrations_pending"` (with `pending:`, the
  number of versions) or `"migrations_unknown"` when the count fails.
  """
  @spec check(module()) :: {200 | 503, body()}
  def check(repo) do
    with :ok <- reachable(repo),
         {:ok, []} <- pending(repo) do
      {200, %{status: "ok"}}
    else
      {:ok, versions} -> error("migrations_pending", pending: length(versions))
      {:error, reason} -> error(reason)
    end
  end

  defp reachable(repo) do
    case repo.query("SELECT 1", []) do
      {:ok, _result} -> :ok
      {:error, _error} -> {:error, "database_unreachable"}
    end
  rescue
    _error -> {:error, "database_unreachable"}
  end

  defp pending(repo) do
    {:ok, LagrangeApp.Release.pending_migrations(repo)}
  rescue
    _error -> {:error, "migrations_unknown"}
  end

  defp error(reason, extra \\ []),
    do: {503, Map.merge(%{status: "error", reason: reason}, Map.new(extra))}
end

if Code.ensure_loaded?(Plug.Conn) and Code.ensure_loaded?(Jason) do
  defmodule LagrangeApp.Health.Plug do
    @moduledoc """
    Sends `LagrangeApp.Health.check/1` as JSON with the product's version
    header, then halts (`deployment/FR-392`). Options: `repo:` (required),
    `version:` a string or `{module, function, args}`, `header:` its name
    (`"x-app-version"`). Mount it with
    `forward "/healthz", LagrangeApp.Health.Plug, repo: MyApp.Repo`.
    """
    @moduledoc tier: :public
    @behaviour Plug

    import Plug.Conn

    @impl Plug
    def init(opts), do: Keyword.validate!(opts, [:repo, version: nil, header: "x-app-version"])

    @impl Plug
    def call(conn, opts) do
      {status, body} = LagrangeApp.Health.check(Keyword.fetch!(opts, :repo))

      conn
      |> version(opts[:header], opts[:version])
      |> put_resp_content_type("application/json")
      |> send_resp(status, Jason.encode!(body))
      |> halt()
    end

    defp version(conn, _header, nil), do: conn

    defp version(conn, header, {module, function, args}),
      do: version(conn, header, apply(module, function, args))

    defp version(conn, header, version) when is_binary(version),
      do: put_resp_header(conn, header, version)
  end
end
