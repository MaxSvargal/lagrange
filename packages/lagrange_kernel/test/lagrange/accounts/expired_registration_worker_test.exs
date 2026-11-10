defmodule Lagrange.Accounts.ExpiredRegistrationWorkerTest do
  @moduledoc "A registration nobody confirmed is removed (`accounts/FR-084`)."
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Accounts.Token
  alias Lagrange.Accounts.User
  alias Lagrange.Accounts.Workers.ExpiredRegistrationWorker
  alias Lagrange.Platform.TestSupport.Generators

  @day :timer.hours(24)

  defp uuid_v7(ms) do
    <<a::binary-size(8), b::binary-size(4)>> =
      ms |> Integer.to_string(16) |> String.downcase() |> String.pad_leading(12, "0")

    "#{a}-#{b}-7000-8000-#{String.pad_leading(Integer.to_string(System.unique_integer([:positive]), 16), 12, "0")}"
  end

  defp registered(days_ago, attrs \\ %{}) do
    ms = System.system_time(:millisecond) - round(days_ago * @day)
    email = "reg-#{System.unique_integer([:positive])}@example.test"

    User
    |> Ash.Seed.seed!(Map.merge(%{id: uuid_v7(ms), email: email, hashed_password: "x"}, attrs))
  end

  defp token(user, expires_at) do
    Ash.Seed.seed!(Token, %{
      jti: Ecto.UUID.generate(),
      subject: "user?id=#{user.id}",
      purpose: "confirm_new_user",
      expires_at: expires_at
    })
  end

  defp run, do: assert(:ok = perform_job(ExpiredRegistrationWorker, %{}))

  defp exists?(user), do: match?({:ok, _}, Ash.get(User, user.id, authorize?: false))

  defp register_again(user) do
    Ash.create(
      User,
      %{
        email: to_string(user.email),
        password: "correct-horse-battery-staple",
        password_confirmation: "correct-horse-battery-staple"
      },
      action: :register_with_password,
      authorize?: false
    )
  end

  @tag scenario: "accounts/FR-084/S1"
  test "an account registered 31 days ago and never confirmed is removed, and its address is free" do
    user = registered(31)
    token(user, DateTime.add(DateTime.utc_now(), -1, :day))

    run()

    refute exists?(user)
    assert {:ok, _again} = register_again(user)
  end

  @tag scenario: "accounts/FR-084/S2"
  @tag subject: "accounts/FR-084/S2/confirmed-and-recent-stay"
  test "a confirmed account of a year and an unconfirmed one of an hour both stay" do
    confirmed = registered(365, %{confirmed_at: DateTime.utc_now()})
    recent = registered(1 / 24)

    run()

    assert exists?(confirmed)
    assert exists?(recent)
  end

  @tag scenario: "accounts/FR-084/S2"
  @tag subject: "accounts/FR-084/S2/twenty-nine-days-stays"
  test "an unconfirmed account of 29 days stays" do
    inside = registered(29)

    run()

    assert exists?(inside)
  end

  @tag scenario: "accounts/FR-084/S2"
  @tag subject: "accounts/FR-084/S2/member-or-live-link-stays"
  test "an old unconfirmed account with a membership or an unexpired link stays" do
    member = registered(40)
    Generators.Accounts.membership(member, Generators.Tenancy.active_tenant())
    linked = registered(40)
    token(linked, DateTime.add(DateTime.utc_now(), 1, :day))

    run()

    assert exists?(member)
    assert exists?(linked)
  end
end
