defmodule SecondProduct.DigestJobTest do
  use SecondProduct.DataCase, async: true

  alias SecondProduct.{DigestJob, Repo, Subscriber}

  setup do
    freeze(~U[2026-03-01 08:00:00Z])

    Repo.insert!(%Subscriber{email: "due@example.test", digest_at: ~U[2026-03-01 08:00:00Z]})
    Repo.insert!(%Subscriber{email: "later@example.test", digest_at: ~U[2026-03-01 09:00:00Z]})
    :ok
  end

  test "mails the due subscriber through the port, at the frozen time" do
    expect_port(:mailer, fn %{to: "due@example.test"} -> :ok end, 1)
    listen([:second_product, :digest, :sent])

    assert {:ok, 1} = perform(%{})
    assert_event([:second_product, :digest, :sent], %{at: ~U[2026-03-01 08:00:00Z]})
  end

  test "an hour on, both are due, in the region the test declares" do
    stub_port(:mailer, SecondProduct.FakeMailer)
    with_env(%{"SECOND_PRODUCT_REGION" => "eu"})
    advance(3_600_000)
    listen([:second_product, :digest, :sent])

    assert {:ok, 2} = Task.async(fn -> perform(%{}) end) |> Task.await()
    assert_event([:second_product, :digest, :sent], %{region: "eu"})
    refute_event([:second_product, :digest, :failed])
  end

  test "the greeting the test configures reaches the job's process" do
    with_config(:second_product, greeting: "bonjour")
    expect_port(:mailer, fn %{greeting: "bonjour"} -> :ok end, 1)

    assert {:ok, 1} = Task.async(fn -> perform(%{}) end) |> Task.await()
  end

  defp perform(args), do: DigestJob.perform(%Oban.Job{args: args})
end
