defmodule Axonn.Billing.Providers.Fake do
  @moduledoc """
  The provider tests and local development script. It moves no money.

  Every write is recorded and `calls/1` returns them; `webhook/1` signs
  events with the configured webhook secret; `subscription_event/1` builds
  one in the platform's shape. URLs point at `fake-billing.test`, which does
  not resolve.

  The recording lives in an unlinked `Agent` that `reset/0` starts, so it
  outlives the starting test process and LiveView processes can record into
  it. Nothing is recorded before the first `reset/0`.

  With `scripted_checkout?: true` in `config :axonn, Axonn.Billing`, the
  checkout URL is the return address itself, so the browser comes straight
  back; the caller delivers the event with `webhook/1` when it chooses.
  """
  @behaviour Axonn.Billing.Provider
  @behaviour Axonn.Webhooks.Inbound

  @base "https://fake-billing.test"
  @signature "x-fake-signature"
  @answers Axonn.Billing.Providers.Fake.Answers

  @impl true
  def key, do: "fake"

  @doc "Forgets every recorded call and every scripted answer."
  @spec reset() :: :ok
  def reset do
    case Agent.start(fn -> [] end, name: __MODULE__) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> Agent.update(__MODULE__, fn _ -> [] end)
    end

    case Agent.start(fn -> %{} end, name: @answers) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> Agent.update(@answers, fn _ -> %{} end)
    end
  end

  @doc """
  Scripts `name`'s answers, one per call in order; the last repeats.
  Without a script a call answers `{:error, :not_scripted}`.
  """
  @spec script(atom(), [term()]) :: :ok
  def script(name, answers) when is_list(answers) and answers != [] do
    Agent.update(@answers, &Map.put(&1, name, answers))
  end

  defp answer(name) do
    case Process.whereis(@answers) do
      nil ->
        {:error, :not_scripted}

      _pid ->
        Agent.get_and_update(@answers, fn scripts ->
          case Map.get(scripts, name) do
            nil -> {{:error, :not_scripted}, scripts}
            [last] -> {last, scripts}
            [head | rest] -> {head, Map.put(scripts, name, rest)}
          end
        end)
    end
  end

  @doc "The recorded calls to `name`, oldest first, as `{name, args}`."
  @spec calls(atom()) :: [{atom(), list()}]
  def calls(name) do
    case Process.whereis(__MODULE__) do
      nil ->
        []

      _pid ->
        Agent.get(__MODULE__, &(&1 |> Enum.reverse() |> Enum.filter(fn {n, _} -> n == name end)))
    end
  end

  @doc "A subscription event in the platform's shape, from keyword options."
  @spec subscription_event(keyword()) :: Axonn.Billing.Provider.event()
  def subscription_event(opts) do
    %{
      ref: Keyword.get_lazy(opts, :ref, fn -> "evt_#{System.unique_integer([:positive])}" end),
      type: Keyword.get(opts, :type, "subscription.updated"),
      occurred_at: Keyword.get_lazy(opts, :occurred_at, &DateTime.utc_now/0),
      customer_ref: Keyword.fetch!(opts, :customer_ref),
      subscription: Keyword.get(opts, :subscription)
    }
  end

  @doc "A signed delivery of `events`: `{raw_body, headers}`."
  @spec webhook([Axonn.Billing.Provider.event()]) :: {binary(), Axonn.Billing.Provider.headers()}
  def webhook(events) do
    body = Jason.encode!(%{"events" => events})
    {body, [{"content-type", "application/json"}, {@signature, sign(body)}]}
  end

  @impl true
  def verify_webhook(body, headers) do
    with {_, given} <- List.keyfind(headers, @signature, 0),
         true <- Plug.Crypto.secure_compare(given, sign(body)),
         {:ok, %{"events" => events}} when is_list(events) <- Jason.decode(body),
         {:ok, events} <- parse_all(events) do
      {:ok, events}
    else
      _ -> {:error, :unverified}
    end
  end

  @impl Axonn.Webhooks.Inbound
  def available?, do: Axonn.Billing.provider() == __MODULE__

  @impl Axonn.Webhooks.Inbound
  def verify(body, headers, _secret) do
    case verify_webhook(body, headers) do
      {:ok, _events} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  @impl Axonn.Webhooks.Inbound
  def normalize(%{"events" => events}) do
    {:ok, parsed} = parse_all(events)
    %{events: parsed}
  end

  @impl Axonn.Webhooks.Inbound
  def idempotency_key(%{"events" => events}), do: Enum.map_join(events, ",", & &1["ref"])

  @impl Axonn.Webhooks.Inbound
  def handle(%{events: events}) do
    Ash.transact(Axonn.Billing.ProviderEvent, fn ->
      Enum.reduce_while(events, :ok, fn event, :ok ->
        case Axonn.Billing.store_event(key(), event) do
          {:ok, _stored} -> {:cont, :ok}
          {:error, error} -> {:halt, {:error, error}}
        end
      end)
    end)
    |> case do
      {:ok, :ok} -> :ok
      {:error, error} -> {:error, error}
    end
  end

  @impl true
  def create_customer(tenant) do
    record(:create_customer, [tenant.id])
    {:ok, "cus_fake_#{tenant.id}"}
  end

  @impl true
  def checkout_url(customer_ref, refs, success_url, cancel_url) do
    record(:checkout_url, [customer_ref, refs, success_url, cancel_url])

    if scripted_checkout?(),
      do: {:ok, success_url},
      else: {:ok, checkout_session(customer_ref, refs, success_url)}
  end

  defp scripted_checkout?,
    do:
      :axonn |> Axonn.Config.get_env(Axonn.Billing, []) |> Keyword.get(:scripted_checkout?, false)

  defp checkout_session(customer_ref, refs, return_url) do
    query =
      URI.encode_query(%{
        "customer" => customer_ref,
        "price" => refs["price"],
        "return" => return_url
      })

    "#{@base}/checkout?#{query}"
  end

  @impl true
  def portal_url(customer_ref, return_url) do
    record(:portal_url, [customer_ref, return_url])

    {:ok,
     "#{@base}/portal?" <> URI.encode_query(%{"customer" => customer_ref, "return" => return_url})}
  end

  @impl true
  def change_plan(subscription_ref, refs, key),
    do: record(:change_plan, [subscription_ref, refs, key])

  @impl true
  def fetch_subscription(subscription_ref) do
    record(:fetch_subscription, [subscription_ref])
    answer(:fetch_subscription)
  end

  @impl true
  def cancel(subscription_ref, key) do
    record(:cancel, [subscription_ref, key])

    case answer(:cancel) do
      {:error, :not_scripted} -> :ok
      scripted -> scripted
    end
  end

  @impl true
  def credit(customer_ref, amount, key), do: record(:credit, [customer_ref, amount, key])

  @impl true
  def report_usage(customer_ref, tokens, key) do
    # The provider deduplicates on the key, as Stripe's meter events do.
    # Atomic, so two concurrent reporters with one key make one call.
    if Process.whereis(__MODULE__) do
      Agent.update(__MODULE__, fn calls ->
        if Enum.any?(calls, &match?({:report_usage, [_, _, ^key]}, &1)),
          do: calls,
          else: [{:report_usage, [customer_ref, tokens, key]} | calls]
      end)
    end

    :ok
  end

  defp record(name, args) do
    if Process.whereis(__MODULE__), do: Agent.update(__MODULE__, &[{name, args} | &1])
    :ok
  end

  defp sign(body) do
    secret = Axonn.Billing.webhook_secret() || Axonn.Billing.Secret.new("")

    :crypto.mac(:hmac, :sha256, Axonn.Billing.Secret.reveal(secret), body)
    |> Base.encode16(case: :lower)
  end

  defp parse_all(events) do
    events
    |> Enum.reduce_while({:ok, []}, fn event, {:ok, acc} ->
      case parse(event) do
        {:ok, parsed} -> {:cont, {:ok, [parsed | acc]}}
        :error -> {:halt, :error}
      end
    end)
    |> case do
      {:ok, parsed} -> {:ok, Enum.reverse(parsed)}
      :error -> :error
    end
  end

  defp parse(%{"ref" => ref, "type" => type, "occurred_at" => at} = event) do
    with {:ok, occurred_at, _} <- DateTime.from_iso8601(at),
         {:ok, subscription} <- parse_subscription(event["subscription"]) do
      {:ok,
       %{
         ref: ref,
         type: type,
         occurred_at: occurred_at,
         customer_ref: event["customer_ref"],
         subscription: subscription
       }}
    else
      _ -> :error
    end
  end

  defp parse(_event), do: :error

  defp parse_subscription(nil), do: {:ok, nil}

  defp parse_subscription(%{"current_period_start" => from, "current_period_end" => to} = s) do
    with {:ok, from, _} <- DateTime.from_iso8601(from),
         {:ok, to, _} <- DateTime.from_iso8601(to) do
      {:ok,
       %{
         ref: s["ref"],
         status: s["status"],
         price: s["price"],
         current_period_start: from,
         current_period_end: to
       }}
    end
  end

  defp parse_subscription(_subscription), do: :error
end
