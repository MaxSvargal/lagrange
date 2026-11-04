defmodule Lagrange.Accounts.ConfirmationLinkHandoff do
  @moduledoc """
  The confirmation link a registration mailed, held for the one request that
  answers the registering surface.

  `Lagrange.Accounts.User.Senders.SendNewUserConfirmationEmail` holds the link when
  `:confirmation_link_on_screen` is on, and the web layer's sign-up takes it
  when it turns the registration into a wait.

  A shared table rather than process state: `Password.RegisterForm` creates
  the account inside its LiveView and redirects, so the sender and the
  controller run in different processes.

  Safe to hand out: keyed by the address, and taken only by the controller
  branch that has just seen that address's registration refused for being
  unconfirmed. `take/1` is `:ets.take/2`, so a link is handed out at most once,
  and nothing is broadcast. Node-local: the interval is one redirect, and a
  lost link is still in the mail. Entries older than `@ttl_ms` are swept.

  `config :lagrange_kernel, :confirmation_link_on_screen` is on by default while the
  platform has no reliable mail service; while on, confirming an address
  proves nothing about owning it. A deployment can turn it off at runtime, so
  readers call `Application.get_env/3` at call time.
  """
  @moduledoc tier: :public
  use GenServer

  @table __MODULE__
  @ttl_ms :timer.minutes(15)
  @sweep_ms :timer.minutes(5)

  @doc false
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @doc "Holds `url` as the confirmation link for `address`, replacing any held one."
  @spec hold(String.t(), String.t()) :: :ok
  def hold(address, url) when is_binary(address) and is_binary(url) do
    :ets.insert(@table, {key(address), url, System.monotonic_time(:millisecond)})
    :ok
  end

  @doc """
  Takes the link held for `address`, or `:error`.

  `:error` is the ordinary answer with the flag off, for a second attempt, and
  after a restart.
  """
  @spec take(term()) :: {:ok, String.t()} | :error
  def take(address) when is_binary(address) do
    key = key(address)

    case :ets.take(@table, key) do
      [{^key, url, _held_at}] -> {:ok, url}
      [] -> :error
    end
  end

  def take(_address), do: :error

  # `Lagrange.Accounts.User.email` is a `ci_string`, and the controller's POST
  # branch reads the address as it was typed.
  defp key(address), do: address |> String.trim() |> String.downcase()

  @impl true
  def init(_opts) do
    # Owned by this process, so the table outlives whichever request or
    # LiveView first wrote to it.
    :ets.new(@table, [:named_table, :public, :set])
    {:ok, schedule_sweep(%{})}
  end

  @impl true
  def handle_info(:sweep, state) do
    cutoff = System.monotonic_time(:millisecond) - @ttl_ms
    :ets.select_delete(@table, [{{:_, :_, :"$1"}, [{:<, :"$1", cutoff}], [true]}])
    {:noreply, schedule_sweep(state)}
  end

  defp schedule_sweep(state) do
    Process.send_after(self(), :sweep, @sweep_ms)
    state
  end
end
