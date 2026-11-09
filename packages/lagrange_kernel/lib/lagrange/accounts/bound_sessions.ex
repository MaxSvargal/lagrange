defmodule Lagrange.Accounts.BoundSessions do
  @moduledoc """
  The request side of `Lagrange.Accounts.BoundSession`: records each session
  bound to an organization and the person's requests on it, and ends it
  past the organization's idle limit (`accounts/FR-062`, `accounts/FR-066`).

  The web layer calls it with the session's token: `bound/4` where the
  binding is written, `seen/4` on each request and each LiveView event the
  person sends, `due/3` when a live page's idle timer fires, and `forget/2`
  where the binding is dropped. A heartbeat calls nothing, so it keeps no
  session alive.

  A request is written at most once every #{30} seconds. The idle limit is
  therefore checked against the last written request plus that interval,
  so a session never ends early and ends at most that much late.

  Every call runs as the platform (`authorize?: false`) and fails toward
  keeping the session: a token with no `jti` or a missing row is not idle.
  """
  @moduledoc tier: :public

  alias Lagrange.Accounts.Authority
  alias Lagrange.Accounts.BoundSession
  alias Lagrange.Accounts.Telemetry
  alias Lagrange.Accounts.Token

  require Ash.Query

  # Seconds between two writes of the person's last request.
  @interval 30

  @typedoc "When the session goes idle if no request arrives first."
  @type deadline :: DateTime.t() | :never

  @doc "Seconds within which a second request on a session records nothing."
  @spec interval() :: pos_integer()
  def interval, do: @interval

  @doc "The PubSub topic a session's open live pages hear `:disconnect` on."
  @spec topic(String.t()) :: String.t()
  def topic(jti) when is_binary(jti), do: "bound_session:" <> jti

  @doc "The `jti` of a session token, or `:error`."
  @spec jti(String.t() | nil) :: {:ok, String.t()} | :error
  def jti(token) when is_binary(token) do
    case AshAuthentication.Jwt.peek(token) do
      {:ok, %{"jti" => jti}} when is_binary(jti) -> {:ok, jti}
      _other -> :error
    end
  end

  def jti(_token), do: :error

  @doc """
  Records that the session holding `token` is bound to `tenant_id`; on a
  switch, drops its row in `previous`, the organization it left.
  """
  @spec bound(map() | nil, Ash.UUID.t(), String.t() | nil, Ash.UUID.t() | nil) :: :ok
  def bound(%{id: user_id}, tenant_id, token, previous) do
    with {:ok, jti} <- jti(token) do
      if is_binary(previous) and previous != tenant_id, do: drop(previous, jti)
      record(user_id, tenant_id, jti)
    end

    :ok
  end

  def bound(_user, _tenant_id, _token, _previous), do: :ok

  @doc """
  A request from the person on the session holding `token`, bound to
  `tenant_id`. Records it, or, past the organization's idle limit, ends
  the session and answers `{:error, :idle}`.
  """
  @spec seen(map() | nil, Ash.UUID.t(), String.t() | nil, DateTime.t()) ::
          {:ok, deadline()} | {:error, :idle}
  def seen(user, tenant_id, token, now \\ DateTime.utc_now())

  def seen(%{id: user_id}, tenant_id, token, now) do
    with {:ok, jti} <- jti(token) do
      case row(tenant_id, jti) do
        nil ->
          record(user_id, tenant_id, jti)
          Telemetry.binding_seen(user_id, tenant_id)
          {:ok, deadline(Authority.idle_after(tenant_id), now)}

        session ->
          limit = Authority.idle_after(tenant_id)

          cond do
            idle?(session, limit, now) ->
              close(session, :idle)

            DateTime.diff(now, session.last_request_at) >= @interval ->
              touch(session)
              Telemetry.binding_seen(user_id, tenant_id)
              {:ok, deadline(limit, now)}

            true ->
              {:ok, deadline(limit, session.last_request_at)}
          end
      end
    else
      :error -> {:ok, :never}
    end
  end

  def seen(_user, _tenant_id, _token, _now), do: {:ok, :never}

  @doc """
  Ends the session holding `token` if it went idle in `tenant_id`, without
  counting this as a request: what a live page's timer asks.
  """
  @spec due(Ash.UUID.t(), String.t() | nil, DateTime.t()) :: {:ok, deadline()} | {:error, :idle}
  def due(tenant_id, token, now \\ DateTime.utc_now()) do
    with {:ok, jti} <- jti(token),
         %BoundSession{} = session <- row(tenant_id, jti) do
      limit = Authority.idle_after(tenant_id)

      if idle?(session, limit, now),
        do: close(session, :idle),
        else: {:ok, deadline(limit, session.last_request_at)}
    else
      _none -> {:ok, :never}
    end
  end

  @doc "Drops the row of the session holding `token` in `tenant_id`: a sign-out or an unbinding."
  @spec forget(Ash.UUID.t() | nil, String.t() | nil) :: :ok
  def forget(tenant_id, token) when is_binary(tenant_id) do
    with {:ok, jti} <- jti(token), do: drop(tenant_id, jti)
    :ok
  end

  def forget(_tenant_id, _token), do: :ok

  # Ends every session of `user` in every organization but the one holding
  # `keep`, telling each with `reason` (`accounts/FR-065`). Their tokens are
  # already revoked by the caller; this closes their rows and live pages.
  @doc false
  @spec end_others(map(), String.t() | nil, :password_changed) :: :ok
  def end_others(%{id: user_id}, keep, reason) do
    BoundSession
    |> Ash.Query.for_read(:of_user_everywhere, %{user_id: user_id}, authorize?: false)
    |> except(keep)
    |> Ash.read!()
    |> Enum.each(&close(&1, reason))
  end

  defp except(query, nil), do: query
  defp except(query, jti), do: Ash.Query.filter(query, jti != ^jti)

  @doc false
  @spec live?(String.t()) :: boolean()
  def live?(jti) do
    now = DateTime.utc_now()

    Token
    |> Ash.Query.filter(jti == ^jti and purpose != "revocation" and expires_at > ^now)
    |> Ash.exists?(authorize?: false)
  end

  defp idle?(_session, :never, _now), do: false

  defp idle?(session, limit, now),
    do: DateTime.diff(now, session.last_request_at) >= limit + @interval

  defp deadline(:never, _from), do: :never
  defp deadline(limit, from), do: DateTime.add(from, limit + @interval)

  defp row(tenant_id, jti) do
    BoundSession
    |> Ash.Query.for_read(:by_jti, %{jti: jti}, Lagrange.Scope.system_opts(tenant_id))
    |> Ash.read_one!()
  end

  defp record(user_id, tenant_id, jti) do
    BoundSession
    |> Ash.Changeset.for_create(
      :record,
      %{user_id: user_id, jti: jti},
      Lagrange.Scope.system_opts(tenant_id)
    )
    |> Ash.create!()
  end

  defp touch(session) do
    session
    |> Ash.Changeset.for_update(:touch, %{}, Lagrange.Scope.system_opts(session.tenant_id))
    |> Ash.update!()
  end

  defp close(session, reason) do
    session
    |> Ash.Changeset.for_destroy(
      :close,
      %{reason: reason},
      Lagrange.Scope.system_opts(session.tenant_id)
    )
    |> Ash.destroy!()

    {:error, :idle}
  end

  defp drop(tenant_id, jti) do
    case row(tenant_id, jti) do
      nil ->
        :ok

      session ->
        session
        |> Ash.Changeset.for_destroy(:forget, %{}, Lagrange.Scope.system_opts(tenant_id))
        |> Ash.destroy!()
    end
  end
end
