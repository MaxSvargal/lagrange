defmodule VisitorSignIn.Test.FakeGoogle do
  @moduledoc """
  Google's token endpoint and keys for the Google provider's tests
  (`accounts/FR-099`), as an `Assent.HTTPAdapter`: `opts` carries the fake's
  pid. A code is issued with `issue/3` and exchanged once, only with the
  PKCE verifier of its challenge; each exchange is told to the test.
  """
  @behaviour Assent.HTTPAdapter

  alias Assent.HTTPAdapter.HTTPResponse

  @issuer "https://accounts.google.com"
  @jwks_uri "https://www.googleapis.com/oauth2/v3/certs"
  @token_uri "https://oauth2.googleapis.com/token"

  def start_link(test) do
    jwk = JOSE.JWK.generate_key({:rsa, 2048})
    Agent.start_link(fn -> %{test: test, jwk: jwk, codes: %{}} end)
  end

  def openid_configuration do
    %{
      "issuer" => @issuer,
      "authorization_endpoint" => "https://accounts.google.com/o/oauth2/v2/auth",
      "token_endpoint" => @token_uri,
      "jwks_uri" => @jwks_uri
    }
  end

  @doc "A code whose exchange answers an id_token with `claims`, for the authorize `url`'s challenge."
  def issue(fake, url, claims) do
    query = url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
    now = System.system_time(:second)

    claims =
      Map.merge(
        %{
          "iss" => @issuer,
          "aud" => query["client_id"],
          "sub" => "g-#{System.unique_integer([:positive])}",
          "iat" => now,
          "exp" => now + 3600,
          "nonce" => query["nonce"]
        },
        claims
      )

    code = "code-#{System.unique_integer([:positive])}"

    Agent.update(fake, fn state ->
      put_in(state.codes[code], {sign(state.jwk, claims), query["code_challenge"]})
    end)

    code
  end

  @impl true
  def request(:get, @jwks_uri, _body, _headers, fake: fake) do
    jwk = Agent.get(fake, & &1.jwk)
    {_fields, public} = jwk |> JOSE.JWK.to_public() |> JOSE.JWK.to_map()

    json(200, %{"keys" => [Map.merge(public, %{"kid" => "k1", "alg" => "RS256", "use" => "sig"})]})
  end

  def request(:post, @token_uri, body, _headers, fake: fake) do
    form = URI.decode_query(body)
    test = Agent.get(fake, & &1.test)
    send(test, {:google_token_request, form})

    entry = Agent.get_and_update(fake, fn state -> pop_in(state.codes[form["code"]]) end)

    case entry do
      {id_token, challenge} ->
        if challenge == verifier_challenge(form["code_verifier"]),
          do:
            json(200, %{"access_token" => "at", "token_type" => "Bearer", "id_token" => id_token}),
          else: json(400, %{"error" => "invalid_grant"})

      nil ->
        json(400, %{"error" => "invalid_grant"})
    end
  end

  defp verifier_challenge(nil), do: nil

  defp verifier_challenge(verifier),
    do: Base.url_encode64(:crypto.hash(:sha256, verifier), padding: false)

  defp sign(jwk, claims) do
    {_fields, token} =
      jwk |> JOSE.JWT.sign(%{"alg" => "RS256", "kid" => "k1"}, claims) |> JOSE.JWS.compact()

    token
  end

  defp json(status, body),
    do:
      {:ok,
       %HTTPResponse{
         status: status,
         headers: [{"content-type", "application/json"}],
         body: Jason.encode!(body)
       }}
end
