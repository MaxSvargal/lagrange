defmodule Lagrange.Operators.Workers.PasskeyChallengeExpiryWorker do
  @moduledoc "Removes expired `Lagrange.Operators.PasskeyChallenge` rows every 15 minutes."
  use Oban.Worker, queue: :maintenance, max_attempts: 3

  require Logger

  @impl Oban.Worker
  def perform(_job) do
    with {:error, errors} <-
           Lagrange.Passkeys.Challenges.expunge(Lagrange.Operators.PasskeyChallenge) do
      Logger.warning("operators: expired passkey challenges not removed: #{inspect(errors)}")
    end

    :ok
  end
end
