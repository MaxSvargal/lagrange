defmodule Lagrange.PasskeysTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  import ExUnit.CaptureLog

  # guards: accounts/FR-030

  alias Lagrange.Passkeys
  alias Lagrange.Test.SoftAuthenticator

  defp with_base_url(key, url, fun) do
    previous = Lagrange.Config.get_env(:lagrange_kernel, key)
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{key => url})

    try do
      fun.()
    after
      LagrangeTestKit.Config.with_config(:lagrange_kernel, %{key => previous})
    end
  end

  describe "relying_party/1" do
    @tag subject: "Lagrange.Passkeys/rp-id-configured-host-never"
    test "the RP ID is the configured host, never a parent domain" do
      with_base_url(:identity_base_url, "https://studio.eu.axonn.example/", fn ->
        assert {:ok, %{id: "studio.eu.axonn.example", origin: "https://studio.eu.axonn.example"}} =
                 Passkeys.relying_party(:studio)
      end)

      with_base_url(:admin_base_url, "https://admin.axonn.example:8443/path", fn ->
        assert {:ok, %{id: "admin.axonn.example", origin: "https://admin.axonn.example:8443"}} =
                 Passkeys.relying_party(:admin)
      end)
    end

    @tag subject: "Lagrange.Passkeys/admin-host-defaults-on-identity-host"
    test "an unset admin base URL takes admin. on the identity host" do
      with_base_url(:admin_base_url, nil, fn ->
        with_base_url(:identity_base_url, "https://studio.axonn.example/", fn ->
          assert {:ok,
                  %{
                    id: "admin.studio.axonn.example",
                    origin: "https://admin.studio.axonn.example"
                  }} =
                   Passkeys.relying_party(:admin)
        end)
      end)
    end

    @tag subject: "Lagrange.Passkeys/admin-off-with-no-identity-host"
    test "with neither base URL the admin's passkeys are off" do
      capture_log(fn ->
        with_base_url(:admin_base_url, nil, fn ->
          with_base_url(:identity_base_url, nil, fn ->
            assert {:error, :unconfigured} = Passkeys.relying_party(:admin)
          end)
        end)
      end)
    end

    @tag subject: "Lagrange.Passkeys/default-port-left-out-origin"
    test "a default port is left out of the origin" do
      with_base_url(:identity_base_url, "http://localhost:80", fn ->
        assert {:ok, %{id: "localhost", origin: "http://localhost"}} =
                 Passkeys.relying_party(:studio)
      end)
    end

    @tag subject: "Lagrange.Passkeys/unset-unusable-base-url-turns"
    test "an unset or unusable base URL turns passkeys off" do
      capture_log(fn ->
        for url <- [nil, "", "not a url", "ftp://files.example", "https://"] do
          with_base_url(:identity_base_url, url, fn ->
            assert {:error, :unconfigured} = Passkeys.relying_party(:studio)
          end)
        end
      end)
    end
  end

  defp origins do
    StreamData.member_of([
      "https://studio.axonn.example",
      "http://studio.axonn.example",
      "https://studio.axonn.example:8443",
      "https://evil.axonn.example",
      "https://axonn.example",
      "https://studio.axonn.example.evil.example"
    ])
  end

  defp rp_ids do
    StreamData.member_of([
      "studio.axonn.example",
      "axonn.example",
      "evil.axonn.example",
      "example"
    ])
  end

  @tag subject: "Lagrange.Passkeys/verify-assertion-3-accepts-assertion"
  property "verify_assertion/3 accepts an assertion only for the configured origin and RP ID" do
    rp = %{id: "studio.axonn.example", origin: "https://studio.axonn.example", name: "Axonn"}
    soft = SoftAuthenticator.new()
    public_key = CBOR.encode(soft.cose_key)

    check all(
            origin <- origins(),
            rp_id <- rp_ids(),
            same_challenge? <- StreamData.boolean(),
            sign_count <- StreamData.integer(0..1000)
          ) do
      challenge = :crypto.strong_rand_bytes(32)
      answered = if same_challenge?, do: challenge, else: :crypto.strong_rand_bytes(32)

      response =
        SoftAuthenticator.assertion(soft, answered,
          origin: origin,
          rp_id: rp_id,
          sign_count: sign_count
        )

      result =
        Passkeys.verify_assertion(response, challenge,
          relying_party: rp,
          credential_id: soft.credential_id,
          public_key: public_key
        )

      if origin == rp.origin and rp_id == rp.id and same_challenge? do
        assert {:ok, %{sign_count: ^sign_count}} = result
      else
        assert {:error, _reason} = result
      end
    end
  end

  @tag subject: "Lagrange.Passkeys/required-user-verification-refuses-assertion"
  test "required user verification refuses an assertion without it" do
    rp = %{id: "studio.axonn.example", origin: "https://studio.axonn.example", name: "Axonn"}
    soft = SoftAuthenticator.new()
    challenge = :crypto.strong_rand_bytes(32)

    response =
      SoftAuthenticator.assertion(soft, challenge, origin: rp.origin, rp_id: rp.id, uv: false)

    opts = [
      relying_party: rp,
      credential_id: soft.credential_id,
      public_key: CBOR.encode(soft.cose_key)
    ]

    assert {:ok, _verified} = Passkeys.verify_assertion(response, challenge, opts)

    assert {:error, _reason} =
             Passkeys.verify_assertion(
               response,
               challenge,
               [user_verification: "required"] ++ opts
             )
  end

  @tag subject: "Lagrange.Passkeys/malformed-response-refused-not-raised"
  test "a malformed response is refused, not raised" do
    for response <- [nil, %{}, %{"response" => %{}}, %{"response" => %{"clientDataJSON" => "!!"}}] do
      assert {:error, _reason} =
               Passkeys.verify_assertion(response, "challenge",
                 relying_party: %{id: "a", origin: "https://a", name: "A"},
                 credential_id: "id",
                 public_key: CBOR.encode(%{})
               )

      assert {:error, _reason} =
               Passkeys.verify_registration(response, "challenge", relying_party: %{})
    end
  end
end
