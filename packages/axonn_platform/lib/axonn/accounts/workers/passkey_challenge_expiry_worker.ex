defmodule Axonn.Accounts.Workers.PasskeyChallengeExpiryWorker do
  @moduledoc "Removes expired `Axonn.Accounts.PasskeyChallenge` rows every 15 minutes."
  use Oban.Worker, queue: :hosting_reconcile, max_attempts: 3

  require Logger

  @impl Oban.Worker
  def perform(_job) do
    with {:error, errors} <- Axonn.Passkeys.Challenges.expunge(Axonn.Accounts.PasskeyChallenge) do
      Logger.warning("accounts: expired passkey challenges not removed: #{inspect(errors)}")
    end

    :ok
  end
end
