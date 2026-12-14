defmodule Lagrange.Accounts.BoundSession.Preparations.LiveOnly do
  @moduledoc """
  Keeps only the sessions whose token still signs in: stored, not revoked,
  not expired. A session that expired or signed out elsewhere is no longer
  one a member can end, so it is not listed (`accounts/FR-066`).

  Leaves out a session past its organization's idle limit too, by the test
  `Lagrange.Accounts.BoundSessions.seen/4` closes on (`accounts/FR-074`).
  The read closes nothing: closing stays with the session's next request
  or its page's timer.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  require Ash.Query

  alias Lagrange.Accounts.Authority
  alias Lagrange.Accounts.BoundSessions
  alias Lagrange.Accounts.Token

  @impl true
  def prepare(query, _opts, _context) do
    Ash.Query.after_action(query, fn _query, sessions ->
      live = live_jtis(Enum.map(sessions, & &1.jti))
      {:ok, sessions |> Enum.filter(&MapSet.member?(live, &1.jti)) |> awake()}
    end)
  end

  defp live_jtis([]), do: MapSet.new()

  defp live_jtis(jtis) do
    now = DateTime.utc_now()

    Token
    |> Ash.Query.filter(jti in ^jtis and purpose != "revocation" and expires_at > ^now)
    |> Ash.Query.select([:jti])
    |> Ash.read!(authorize?: false)
    |> MapSet.new(& &1.jti)
  end

  # One limit per organization, asked once for the read.
  defp awake(sessions) do
    now = DateTime.utc_now()

    limits =
      sessions
      |> Enum.map(& &1.tenant_id)
      |> Enum.uniq()
      |> Map.new(&{&1, Authority.idle_after(&1)})

    Enum.reject(sessions, &BoundSessions.idle?(&1, limits[&1.tenant_id], now))
  end
end
