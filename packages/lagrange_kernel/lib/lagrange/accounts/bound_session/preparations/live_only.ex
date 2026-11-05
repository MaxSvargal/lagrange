defmodule Lagrange.Accounts.BoundSession.Preparations.LiveOnly do
  @moduledoc """
  Keeps only the sessions whose token still signs in: stored, not revoked,
  not expired. A session that expired or signed out elsewhere is no longer
  one a member can end, so it is not listed (`accounts/FR-066`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  require Ash.Query

  alias Lagrange.Accounts.Token

  @impl true
  def prepare(query, _opts, _context) do
    Ash.Query.after_action(query, fn _query, sessions ->
      live = live_jtis(Enum.map(sessions, & &1.jti))
      {:ok, Enum.filter(sessions, &MapSet.member?(live, &1.jti))}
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
end
