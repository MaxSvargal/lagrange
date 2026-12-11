defmodule Lagrange.Accounts.BoundSessions do
  @moduledoc """
  The request side of `Lagrange.Accounts.BoundSession`: records each session
  bound to an organization and the person's requests on it, and ends it
  past the organization's idle limit (`accounts/FR-062`, `accounts/FR-066`).

  The web layer calls it with the session's token: `bound/4` where the
  binding is written, `seen/4` on each request and each LiveView event the
  person sends, `due/3` when a live page's idle timer fires, and `left/4`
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
  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.BoundSession
  alias Lagrange.Accounts.Telemetry
  alias Lagrange.Accounts.Token

  require Ash.Query

  # Seconds between two writes of the person's last request.
  @interval 30

  @user_agent 512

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

  @typedoc "Where a session binds from; either key may be absent."
  @type client :: %{optional(:client_address) => String.t(), optional(:user_agent) => String.t()}

  @doc """
  Records that the session holding `token` is bound to `tenant_id` from
  `client`; on a switch, drops its row in `previous`, the organization it
  left.

  Tells the binding's start, and on a switch the end in `previous`
  (`accounts/FR-072`), each with its row id as `session_id`. A re-binding
  of the organization already recorded tells nothing.
  """
  @spec bound(map() | nil, Ash.UUID.t(), String.t() | nil, Ash.UUID.t() | nil, client()) :: :ok
  def bound(user, tenant_id, token, previous, client \\ %{})

  def bound(%{id: user_id}, tenant_id, token, previous, client) do
    switch? = is_binary(previous) and previous not in ["", tenant_id]

    case jti(token) do
      {:ok, jti} ->
        if switch?, do: ended(user_id, previous, drop(previous, jti), :switch)
        existing = row(tenant_id, jti)
        session = record(user_id, tenant_id, jti, client)
        if is_nil(existing), do: Telemetry.binding_established(user_id, tenant_id, session.id)

      :error ->
        if switch?, do: Telemetry.binding_ended(user_id, previous, :switch)
        if previous != tenant_id, do: Telemetry.binding_established(user_id, tenant_id)
    end

    :ok
  end

  def bound(_user, _tenant_id, _token, _previous, _client), do: :ok

  @doc """
  The session holding `token` left `tenant_id` for `reason`, a sign-out or
  a refusal by the product's authority: drops its row and tells the end
  with the row's id (`accounts/FR-072`). The token is the caller's to keep
  or revoke.
  """
  @spec left(map() | nil, Ash.UUID.t() | nil, String.t() | nil, Telemetry.ended_reason()) :: :ok
  def left(%{id: user_id}, tenant_id, token, reason) when is_binary(tenant_id) do
    session =
      case jti(token) do
        {:ok, jti} -> drop(tenant_id, jti)
        :error -> nil
      end

    ended(user_id, tenant_id, session, reason)
  end

  def left(_user, _tenant_id, _token, _reason), do: :ok

  defp ended(user_id, tenant_id, session, reason),
    do: Telemetry.binding_ended(user_id, tenant_id, reason, session && session.id)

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

  @doc "Drops the row of the session holding `token` in `tenant_id`, telling no end; `left/4` tells one."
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

  @doc """
  Ends every live session bound to `tenant_id` whose next request the
  product's authority would refuse (`accounts/FR-074`), asking what
  `Lagrange.Accounts.Binding` asks on a request. Each is told with the
  reason `:refused_by_product` and its open pages leave; a session held
  for a password change stays. Tokens stay, so the person keeps their other
  organizations. Runs as the platform and answers how many it ended.
  """
  @spec end_refused(Ash.UUID.t()) :: non_neg_integer()
  def end_refused(tenant_id) when is_binary(tenant_id) do
    sessions =
      BoundSession
      |> Ash.Query.for_read(:live, %{}, Lagrange.Scope.system_opts(tenant_id))
      |> Ash.read!()

    users =
      sessions
      |> Enum.map(& &1.user_id)
      |> Enum.uniq()
      |> then(&Ash.read!(Ash.Query.filter(Lagrange.Accounts.User, id in ^&1), authorize?: false))
      |> Map.new(&{&1.id, &1})

    sessions
    |> Enum.filter(
      &(Binding.verify(users[&1.user_id], tenant_id) == {:error, :refused_by_product})
    )
    |> Enum.map(fn session ->
      forget_row(session)

      Phoenix.PubSub.broadcast(
        Lagrange.Platform.Config.pubsub(),
        topic(session.jti),
        :disconnect
      )

      ended(session.user_id, tenant_id, session, :refused_by_product)
    end)
    |> length()
  end

  # Drops every row of the person in `tenant_id`, whose membership there
  # ended, telling each end (`accounts/FR-073`). Tokens stay: the person
  # keeps their other organizations, and the next request here is refused
  # as not a member.
  @doc false
  @spec withdrawn(Ash.UUID.t(), Ash.UUID.t()) :: :ok
  def withdrawn(user_id, tenant_id) do
    BoundSession
    |> Ash.Query.for_read(:read, %{}, Lagrange.Scope.system_opts(tenant_id))
    |> Ash.Query.filter(user_id == ^user_id)
    |> Ash.read!()
    |> Enum.each(fn session ->
      forget_row(session)
      ended(user_id, tenant_id, session, :membership_withdrawn)
    end)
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

  # Whether `session` went idle under `limit` by `now`: what `seen/4` and
  # `due/3` close on, and what the live list leaves out (`accounts/FR-074`).
  @doc false
  @spec idle?(BoundSession.t(), pos_integer() | :never, DateTime.t()) :: boolean()
  def idle?(_session, :never, _now), do: false

  def idle?(session, limit, now),
    do: DateTime.diff(now, session.last_request_at) >= limit + @interval

  defp deadline(:never, _from), do: :never
  defp deadline(limit, from), do: DateTime.add(from, limit + @interval)

  defp row(tenant_id, jti) do
    BoundSession
    |> Ash.Query.for_read(:by_jti, %{jti: jti}, Lagrange.Scope.system_opts(tenant_id))
    |> Ash.read_one!()
  end

  defp record(user_id, tenant_id, jti, client \\ %{}) do
    BoundSession
    |> Ash.Changeset.for_create(
      :record,
      %{
        user_id: user_id,
        jti: jti,
        client_address: client[:client_address],
        user_agent: client[:user_agent] && String.slice(client[:user_agent], 0, @user_agent)
      },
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

  # The row dropped, or `nil` when there was none.
  defp drop(tenant_id, jti) do
    case row(tenant_id, jti) do
      nil ->
        nil

      session ->
        forget_row(session)
        session
    end
  end

  defp forget_row(session) do
    session
    |> Ash.Changeset.for_destroy(:forget, %{}, Lagrange.Scope.system_opts(session.tenant_id))
    |> Ash.destroy!()
  end
end
