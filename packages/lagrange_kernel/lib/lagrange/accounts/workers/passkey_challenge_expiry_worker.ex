defmodule Lagrange.Accounts.Workers.PasskeyChallengeExpiryWorker do
  @moduledoc "Removes expired `Lagrange.Accounts.PasskeyChallenge` rows every 15 minutes."
  use Oban.Worker, queue: :maintenance, max_attempts: 3

  require Logger

  @impl Oban.Worker
  def perform(_job) do
    with {:error, errors} <-
           Lagrange.Passkeys.Challenges.expunge(Lagrange.Accounts.PasskeyChallenge) do
      Logger.warning("accounts: expired passkey challenges not removed: #{inspect(errors)}")
    end

    :ok
  end
end
