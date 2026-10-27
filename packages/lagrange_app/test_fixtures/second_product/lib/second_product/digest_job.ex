defmodule SecondProduct.DigestJob do
  @moduledoc "The scheduled job: mails every subscriber whose digest is due."
  use Oban.Worker, queue: :digests

  import Ecto.Query

  alias SecondProduct.{Mailer, Repo, Subscriber}

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    now = LagrangeApp.Clock.now()
    due = Repo.all(from s in Subscriber, where: s.digest_at <= ^now)

    sent =
      for subscriber <- due do
        :ok = Mailer.impl().deliver(%{to: subscriber.email, greeting: SecondProduct.greeting()})
        subscriber
      end

    :telemetry.execute([:second_product, :digest, :sent], %{count: length(sent)}, %{
      region: SecondProduct.region(),
      at: now
    })

    {:ok, length(sent)}
  end
end
