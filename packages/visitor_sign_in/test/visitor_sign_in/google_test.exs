defmodule VisitorSignIn.GoogleTest do
  # protects: Google signs in only with this client's token, for the browser that started it, once
  use VisitorSignIn.ProviderCase,
    async: true,
    provider: VisitorSignIn.Providers.Google,
    ttl: 600

  import ExUnit.CaptureLog

  alias VisitorSignIn.Providers.Google
  alias VisitorSignIn.Test.FakeGoogle

  setup do
    {:ok, store} = VisitorSignIn.Store.Memory.start_link()
    {:ok, fake} = FakeGoogle.start_link(self())

    ctx = %{
      host: "a.example",
      browser: "browser-a",
      store: {VisitorSignIn.Store.Memory, store},
      now: System.system_time(:second),
      settings: %{client_id: "own-client.apps.googleusercontent.com"},
      secrets: %{client_secret: "own-secret"},
      return_to: "https://a.example/sign-in/google",
      assent: [
        openid_configuration: FakeGoogle.openid_configuration(),
        http_adapter: {FakeGoogle, fake: fake}
      ]
    }

    %{ctx: ctx, fake: fake}
  end

  def answer(%{ctx: ctx, fake: fake}), do: answer(ctx, fake, %{})

  defp answer(ctx, fake, claims) do
    assert {:redirect, url} = Google.start(%{}, ctx)
    state = url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query() |> Map.fetch!("state")
    {%{"state" => state, "code" => FakeGoogle.issue(fake, url, claims)}, ctx}
  end

  test "a visitor signs in with a verified email", %{ctx: ctx, fake: fake} do
    {params, ctx} =
      answer(ctx, fake, %{"sub" => "g-1", "email" => "ann@example.com", "email_verified" => true})

    assert {:ok,
            %{provider: :google, subject: "g-1", email: "ann@example.com", email_verified?: true}} =
             Google.finish(params, ctx)

    assert_received {:google_token_request, %{"code_verifier" => _verifier}}
  end

  @tag scenario: "accounts/FR-099/S1"
  test "a token for another client", %{ctx: ctx, fake: fake} do
    {params, ctx} = answer(ctx, fake, %{"aud" => "other-client.apps.googleusercontent.com"})

    log = capture_log(fn -> assert {:error, :invalid} = Google.finish(params, ctx) end)

    assert log =~ "Google sign-in refused"
    assert log =~ "aud"
    refute log =~ ~r/eyJ[\w-]+\.[\w-]+\.[\w-]+/
  end

  @tag scenario: "accounts/FR-099/S2"
  test "a state from another browser", %{ctx: ctx, fake: fake} do
    {params, ctx} = answer(ctx, fake, %{})

    assert {:error, :invalid} = Google.finish(params, %{ctx | browser: "browser-b"})
    refute_received {:google_token_request, _form}
  end
end
