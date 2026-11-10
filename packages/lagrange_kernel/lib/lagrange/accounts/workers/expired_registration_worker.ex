defmodule Lagrange.Accounts.Workers.ExpiredRegistrationWorker do
  @moduledoc "Removes registrations nobody confirmed within seven days (`accounts/FR-084`)."
  use Oban.Worker, queue: :maintenance, max_attempts: 3

  require Logger

  @max_age_ms :timer.hours(24 * 7)

  @impl Oban.Worker
  def perform(_job) do
    Lagrange.Accounts.User
    |> Ash.Query.for_read(:abandoned_registrations, %{registered_before: cutoff()},
      authorize?: false
    )
    |> Ash.read!()
    |> Enum.each(&discard/1)

    :ok
  end

  defp cutoff do
    now_ms = System.system_time(:millisecond)

    <<ms_hex::binary-size(12)>> =
      (now_ms - @max_age_ms)
      |> Integer.to_string(16)
      |> String.downcase()
      |> String.pad_leading(12, "0")

    <<a::binary-size(8), b::binary-size(4)>> = ms_hex
    "#{a}-#{b}-7000-8000-000000000000"
  end

  defp discard(user) do
    with {:error, error} <- Ash.destroy(user, action: :discard_unconfirmed, authorize?: false) do
      Logger.warning("accounts: unconfirmed account #{user.id} not removed: #{inspect(error)}")
    end
  end
end
