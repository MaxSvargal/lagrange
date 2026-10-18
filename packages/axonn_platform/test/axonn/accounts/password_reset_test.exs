defmodule Axonn.Accounts.PasswordResetTest do
  @moduledoc """
  The three answers `Axonn.Accounts.PasswordReset` gives, which are the whole
  reason it exists beside
  `AshAuthentication.Strategy.Password.RequestPasswordReset` — that one returns
  `:ok` for all three.

  ⚠️ `async: false`: the provider-failure test binds a `Swoosh.ApiClient`
  globally, exactly as `Axonn.Accounts.IdentityMailTest` does.
  """
  # Sync: swaps the node-wide Swoosh :api_client.
  use Axonn.Platform.DataCase, async: false
  # guards: 87c3b1ea9, the reset form reported sent for unregistered or refused addresses

  import Swoosh.TestAssertions

  alias Axonn.Accounts.PasswordReset
  alias Axonn.Platform.TestSupport.Generators

  defmodule Client do
    @moduledoc "A `Swoosh.ApiClient` answering whatever the test put in `:persistent_term`."
    @behaviour Swoosh.ApiClient

    @impl true
    def init, do: :ok

    @impl true
    def post(_url, _headers, _body, _email), do: :persistent_term.get({__MODULE__, :response})
  end

  defp bind_client(response) do
    previous = Application.get_env(:swoosh, :api_client)
    Application.put_env(:swoosh, :api_client, Client)
    :persistent_term.put({Client, :response}, response)

    on_exit(fn ->
      Application.put_env(:swoosh, :api_client, previous)
      :persistent_term.erase({Client, :response})
    end)
  end

  @tag subject: "Axonn.Accounts.PasswordReset/unregistered-address-reported-such"
  test "🔒 an unregistered address is reported as such" do
    assert {:error, :no_account} =
             PasswordReset.request("nobody-#{System.unique_integer([:positive])}@example.test")
  end

  @tag subject: "Axonn.Accounts.PasswordReset/blank-address-lookup"
  test "🔒 a blank address is not a lookup" do
    assert {:error, :no_account} = PasswordReset.request("   ")
  end

  @tag subject: "Axonn.Accounts.PasswordReset/registered-address-sent-reset-link"
  test "🔒 a registered address is sent the reset link, and `:ok` means the adapter took it" do
    {user, _password} = Generators.Accounts.user()

    assert :ok = PasswordReset.request(to_string(user.email))

    # ⚠️ Delivered, not enqueued. `deliver_now/1` is what makes "we sent it"
    # true, and asserting on an `Oban.Job` here would pass just as well against
    # the queued path this replaced.
    assert_email_sent(fn email ->
      assert email.subject == "Reset your password"
      assert [{_name, address}] = email.to
      assert address == to_string(user.email)
      assert email.html_body =~ "/password-reset/"
    end)
  end

  @tag subject: "Axonn.Accounts.PasswordReset/refusal-provider-never-reported-sent"
  test "🔒 a refusal from the provider is never reported as sent" do
    {user, _password} = Generators.Accounts.user()
    bind_client({:ok, 400, [], %{"status" => "error", "code" => 101, "message" => "bad key"}})

    assert {:error, _reason} = PasswordReset.request(to_string(user.email))
  end
end
