defmodule LagrangeWeb.Live.SessionHook do
  @moduledoc """
  Keeps a live page's bound session honest (`accounts/FR-062`,
  `accounts/FR-066`).

    * An event the person sends counts as a request on the session
      (`Lagrange.Accounts.BoundSessions.seen/4`), recorded off the page's
      process at most once per `BoundSessions.interval/0`, so a press never
      waits on the database (`studio/FR-335`); a heartbeat sends none, so it
      keeps nothing alive.
    * A timer fires at the organization's idle deadline; if no request came
      in the meantime the session ends and the page goes to that same page,
      whose request finds no session and asks for sign-in, remembering it.
    * A session ended by a member, or idle in another page, closes this one
      at once: its `:disconnect` reaches the `:revocable` hook
      `LagrangeWeb.LiveUserAuth` attaches, which sends the page to sign-in.

  Runs after `LagrangeWeb.Live.ScopeHook`, on the connected mount only: the
  dead render's request already passed `LagrangeWeb.Plugs.BindOrganization`.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Shell.Hooks"
  import Phoenix.LiveView, only: [attach_hook: 4, connected?: 1, put_private: 3, redirect: 2]

  alias Lagrange.Accounts.BoundSessions
  alias Lagrange.Scope

  @due {__MODULE__, :idle_due}
  @seen {__MODULE__, :seen}

  def on_mount(:default, _params, session, socket) do
    with true <- connected?(socket),
         %Scope{} = scope <- socket.assigns[:scope],
         token when is_binary(token) <- session["user_token"],
         {:ok, jti} <- BoundSessions.jti(token) do
      Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), BoundSessions.topic(jti))

      bound = %{
        token: token,
        tenant_id: Scope.tenant_id(scope),
        timer: nil,
        writing: nil,
        seen_at: nil
      }

      socket =
        socket
        |> put_private(:bound_session, bound)
        |> attach_hook(:bound_session, :handle_info, &handle_info/2)
        |> attach_hook(:bound_session, :handle_event, &handle_event/3)
        |> navigation()

      # A reconnect is no request of the person's; past the deadline the
      # session ends here, and the page's address is not known yet.
      case BoundSessions.due(bound.tenant_id, token) do
        {:ok, deadline} ->
          {:cont, schedule(socket, deadline)}

        {:error, :idle} ->
          {:halt, redirect(socket, to: LagrangeWeb.Auth.Door.path(socket, "sign-in"))}
      end
    else
      _not_bound -> {:cont, socket}
    end
  end

  # A live navigation is a request the person sent without an HTTP one; a
  # page outside the router has none.
  defp navigation(%{router: nil} = socket), do: socket

  defp navigation(socket),
    do: attach_hook(socket, :bound_session, :handle_params, &handle_params/3)

  # A write in flight answers with the next deadline.
  defp handle_info(@due, %{private: %{bound_session: %{writing: ref}}} = socket)
       when is_reference(ref),
       do: {:halt, socket}

  defp handle_info(@due, socket) do
    %{token: token, tenant_id: tenant_id} = socket.private.bound_session

    case BoundSessions.due(tenant_id, token) do
      {:ok, deadline} -> {:halt, schedule(socket, deadline)}
      {:error, :idle} -> {:halt, ended(socket)}
    end
  end

  defp handle_info({@seen, {:ok, deadline}}, socket), do: {:halt, schedule(socket, deadline)}
  defp handle_info({@seen, {:error, :idle}}, socket), do: {:halt, ended(socket)}

  defp handle_info(
         {:DOWN, ref, :process, _pid, reason},
         %{private: %{bound_session: %{writing: ref}}} = socket
       ) do
    if reason != :normal, do: send(self(), @due)
    {:halt, put_bound(socket, :writing, nil)}
  end

  defp handle_info(_message, socket), do: {:cont, socket}

  defp handle_event(_event, _params, socket), do: {:cont, seen(socket)}

  defp handle_params(_params, uri, socket) do
    socket = put_bound(socket, :path, uri |> URI.parse() |> path())
    {:cont, seen(socket)}
  end

  defp seen(socket) do
    %{token: token, tenant_id: tenant_id, writing: writing, seen_at: seen_at} =
      socket.private.bound_session

    now = System.monotonic_time(:second)

    if writing || (seen_at && now - seen_at < BoundSessions.interval()) do
      socket
    else
      page = self()
      user = socket.assigns[:current_user]

      {:ok, pid} =
        Task.start(fn -> send(page, {@seen, BoundSessions.seen(user, tenant_id, token)}) end)

      socket
      |> put_bound(:writing, Process.monitor(pid))
      |> put_bound(:seen_at, now)
    end
  end

  # The page itself: its request finds no session and goes to sign-in,
  # which brings the person back here (`LagrangeWeb.Plugs.RequireUser`).
  defp ended(socket), do: redirect(socket, to: Map.get(socket.private.bound_session, :path, "/"))

  defp schedule(socket, deadline) do
    bound = socket.private.bound_session
    if bound.timer, do: Process.cancel_timer(bound.timer)

    timer =
      case deadline do
        :never ->
          nil

        at ->
          Process.send_after(
            self(),
            @due,
            max(DateTime.diff(at, DateTime.utc_now(), :millisecond), 0)
          )
      end

    put_bound(socket, :timer, timer)
  end

  defp put_bound(socket, key, value),
    do: put_private(socket, :bound_session, Map.put(socket.private.bound_session, key, value))

  defp path(%URI{path: path, query: nil}), do: path || "/"
  defp path(%URI{path: path, query: query}), do: (path || "/") <> "?" <> query
end
