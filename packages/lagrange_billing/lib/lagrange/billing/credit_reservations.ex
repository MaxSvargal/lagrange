defmodule Lagrange.Billing.CreditReservations do
  @moduledoc """
  Holds credits for work in flight (`billing/FR-032`, `billing/FR-033`): a hold
  from the plan's included credits and then the soonest-expiring grants, taken
  whole or not at all under the tenant's lock; settling in named parts, each
  once; closing, which returns what was not settled to the latest-expiring
  sources; and the release of a hold left open past its time.
  """
  @moduledoc tier: :public

  require Ash.Query
  require Logger

  alias Lagrange.Billing
  alias Lagrange.Billing.{CreditGrant, CreditPacks, CreditReservation, PeriodStanding}

  @hold_seconds 86_400

  @type refusal :: {:insufficient_credits, pos_integer()} | :key_reused | term()

  @doc """
  Reserves `credits` of `tenant_id` under `key`. The same key and amount
  answers the first reservation; the same key with another amount is refused
  with `:key_reused`; a balance that falls short refuses with
  `{:insufficient_credits, short}` and holds nothing. `opts`: `now`,
  `hold_for` (seconds the hold may stay open, default one day).
  """
  @spec reserve(Ash.UUID.t(), String.t(), pos_integer(), keyword()) ::
          {:ok, CreditReservation.t()} | {:error, refusal()}
  def reserve(tenant_id, key, credits, opts \\ [])
      when is_binary(key) and is_integer(credits) and credits > 0 do
    now = now(opts)

    locked(tenant_id, fn ->
      case fetch(tenant_id, key) do
        %CreditReservation{credits: ^credits} = held -> {:ok, held}
        %CreditReservation{} -> {:error, :key_reused}
        nil -> hold(tenant_id, key, credits, now, opts)
      end
    end)
  end

  defp hold(tenant_id, key, credits, now, opts) do
    with {:ok, standing} <- PeriodStanding.of(tenant_id, now: now),
         allowance = min(credits, standing.allowance_left || credits),
         {:ok, holds} <- take(CreditPacks.spendable(tenant_id, now), credits - allowance, []) do
      for {grant, n} <- holds, do: Billing.draw_credits!(grant, n, system())

      {:ok,
       Billing.hold_credits!(
         %{
           tenant_id: tenant_id,
           key: key,
           credits: credits,
           allowance_held: allowance,
           grant_holds: Map.new(holds, fn {grant, n} -> {grant.id, n} end),
           hold_until: DateTime.add(now, Keyword.get(opts, :hold_for, @hold_seconds), :second)
         },
         system(tenant: tenant_id)
       )}
    end
  end

  defp take(_grants, 0, holds), do: {:ok, Enum.reverse(holds)}
  defp take([], short, _holds), do: {:error, {:insufficient_credits, short}}

  defp take([grant | rest], due, holds) do
    n = min(due, grant.credits_left)

    case take(rest, due - n, [{grant, n} | holds]) do
      {:error, {:insufficient_credits, short}} -> {:error, {:insufficient_credits, short}}
      ok -> ok
    end
  end

  @doc """
  Settles `credits` of reservation `key` as `part`. A part settles once, and
  the settled credits never pass what is held: an excess is reported to
  operators and never charged. A part settled after the reservation closed or
  was released charges nothing and is reported.
  """
  @spec settle(Ash.UUID.t(), String.t(), String.t() | atom(), non_neg_integer(), keyword()) ::
          {:ok, CreditReservation.t()} | {:error, :not_found | term()}
  def settle(tenant_id, key, part, credits, opts \\ [])
      when is_integer(credits) and credits >= 0 do
    part = to_string(part)

    locked(tenant_id, fn ->
      case fetch(tenant_id, key) do
        nil ->
          {:error, :not_found}

        %CreditReservation{closed_at: closed} = held when not is_nil(closed) ->
          event(:late_part, held, %{part: part, credits: credits})
          {:ok, held}

        %CreditReservation{parts: parts} = held when is_map_key(parts, part) ->
          {:ok, held}

        %CreditReservation{} = held ->
          settle_part(held, part, credits, opts)
      end
    end)
  end

  defp settle_part(held, part, credits, _opts) do
    take = min(credits, held.credits - held.settled_credits)
    if credits > take, do: event(:excess, held, %{part: part, excess: credits - take})

    {:ok,
     Billing.settle_credit_reservation!(
       held,
       %{parts: Map.put(held.parts, part, take), settled_credits: held.settled_credits + take},
       system(tenant: held.tenant_id)
     )}
  end

  @doc """
  Closes reservation `key`, returning what was not settled to the sources it
  came from, the latest-expiring first. A closed reservation answers itself.
  `opts`: `now`.
  """
  @spec close(Ash.UUID.t(), String.t(), keyword()) ::
          {:ok, CreditReservation.t()} | {:error, :not_found | term()}
  def close(tenant_id, key, opts \\ []) do
    now = now(opts)

    locked(tenant_id, fn ->
      case fetch(tenant_id, key) do
        nil -> {:error, :not_found}
        %CreditReservation{closed_at: closed} = held when not is_nil(closed) -> {:ok, held}
        %CreditReservation{} = held -> finish(held, held.settled_credits, now)
      end
    end)
  end

  @doc """
  Releases every reservation still open past its hold time, in full, and
  reports each to operators. Returns how many it released. `opts`: `now`.
  """
  @spec release_abandoned(keyword()) :: non_neg_integer()
  def release_abandoned(opts \\ []) do
    now = now(opts)

    CreditReservation
    |> Ash.Query.for_read(:open_until, %{now: now})
    |> Ash.read!(system())
    |> Enum.reduce(0, fn %CreditReservation{tenant_id: tenant_id, key: key}, released ->
      locked(tenant_id, fn ->
        case fetch(tenant_id, key) do
          %CreditReservation{closed_at: nil} = held ->
            event(:released, held, %{credits: held.credits, hold_until: held.hold_until})
            {:ok, _} = finish(held, 0, now)
            true

          _closed ->
            false
        end
      end)
      |> case do
        true -> released + 1
        _not_released -> released
      end
    end)
  end

  defp finish(held, settled, now) do
    held
    |> returns(settled)
    |> Enum.each(fn {grant, n} -> give_back(held, grant, n, now) end)

    {:ok,
     Billing.close_credit_reservation!(
       held,
       %{settled_credits: settled, closed_at: now},
       system(tenant: held.tenant_id)
     )}
  end

  defp returns(held, settled) do
    ids = Map.keys(held.grant_holds)

    grants =
      CreditGrant
      |> Ash.Query.filter(id in ^ids)
      |> Ash.Query.sort(expires_at: :asc, inserted_at: :asc)
      |> Ash.Query.set_tenant(held.tenant_id)
      |> Ash.read!(system())

    {_left, returned} =
      Enum.reduce(grants, {max(settled - held.allowance_held, 0), []}, fn grant, {left, acc} ->
        hold = Map.fetch!(held.grant_holds, grant.id)
        spent = min(left, hold)
        {left - spent, if(hold > spent, do: [{grant, hold - spent} | acc], else: acc)}
      end)

    returned
  end

  defp give_back(held, grant, n, now) do
    cond do
      grant.refunded_at != nil ->
        :ok

      DateTime.compare(grant.expires_at, now) == :gt ->
        Billing.give_back_credits!(grant, n, system())

      true ->
        Billing.grant_credits!(
          %{
            tenant_id: held.tenant_id,
            pack_key: grant.pack_key,
            credits: n,
            expires_at: DateTime.add(now, Billing.returned_credit_days(), :day),
            provider: "returned",
            payment_ref: "returned:#{held.id}:#{grant.id}",
            amount: 0,
            currency: grant.currency,
            returned_from_id: grant.id
          },
          system(tenant: held.tenant_id)
        )
    end
  end

  @doc """
  What reservations contribute to `tenant_id`'s standing for the period
  `[from, to)`: the included credits held by open ones, the grant credits they
  hold, and the included credits the ones closed in the period settled.
  """
  @spec figures(Ash.UUID.t(), DateTime.t(), DateTime.t()) :: %{
          held_allowance: non_neg_integer(),
          held_grants: non_neg_integer(),
          settled_allowance: non_neg_integer()
        }
  def figures(tenant_id, from, to) do
    CreditReservation
    |> Ash.Query.for_read(:relevant, %{from: from, to: to})
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.read!(system())
    |> Enum.reduce(%{held_allowance: 0, held_grants: 0, settled_allowance: 0}, fn
      %{closed_at: nil} = open, acc ->
        %{
          acc
          | held_allowance: acc.held_allowance + open.allowance_held,
            held_grants: acc.held_grants + (open.grant_holds |> Map.values() |> Enum.sum())
        }

      closed, acc ->
        %{
          acc
          | settled_allowance:
              acc.settled_allowance + min(closed.settled_credits, closed.allowance_held)
        }
    end)
  end

  defp system(opts \\ []), do: CreditPacks.system(opts)

  defp fetch(tenant_id, key) do
    CreditReservation
    |> Ash.Query.for_read(:by_key, %{key: key})
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.read_one!(system())
  end

  defp locked(tenant_id, fun) do
    CreditPacks.with_tenant_lock(tenant_id, fun)
  rescue
    error in [Ash.Error.Invalid, Ash.Error.Unknown, Ash.Error.Forbidden] -> {:error, error}
  end

  defp event(kind, held, meta) do
    metadata =
      Map.merge(%{tenant_id: held.tenant_id, key: held.key, reservation_id: held.id}, meta)

    Logger.error("billing: credit reservation #{kind}: #{inspect(metadata)}")
  end

  defp now(opts), do: Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
end
