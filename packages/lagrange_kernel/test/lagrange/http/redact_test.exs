defmodule Lagrange.Http.RedactTest do
  @moduledoc """
  `platform/FR-285/S1` to `S3`: a named secret is masked in every encoding a
  call can carry it in, sensitive keys are masked without being named, and
  masking is total over generated input.
  """
  # protects: no secret reaches an exchange entry in any form
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Http.Redact

  @secret "p@ss w0rd/1"
  @marker "[REDACTED]"

  defp forms(secret) do
    [
      secret,
      URI.encode_www_form(secret),
      URI.encode(secret, &URI.char_unreserved?/1),
      Base.encode64(secret),
      Base.encode64("acme:" <> secret)
    ]
  end

  @tag scenario: "platform/FR-285/S1"
  test "a secret in a query, a form body, a JSON body, a Basic header and a Base64 field is masked" do
    summary = %{
      "url" => "https://sms.example/send?login=acme&pass=#{URI.encode_www_form(@secret)}",
      "headers" => %{"authorization" => ["Basic " <> Base.encode64("acme:" <> @secret)]},
      "form" => "login=acme&pass=#{URI.encode_www_form(@secret)}&to=%2B15550100",
      "json" => Jason.encode!(%{"login" => "acme", "pass" => @secret}),
      "body" =>
        "auth=#{Base.encode64(@secret)}; echoed: Basic #{Base.encode64("acme:" <> @secret)}"
    }

    redacted = Redact.redact(summary, secrets: [@secret])
    text = inspect(redacted, limit: :infinity, printable_limit: :infinity)

    for form <- forms(@secret), do: refute(text =~ form, "#{form} survived")

    assert redacted["url"] == "https://sms.example/send?login=acme&pass=#{@marker}"
    assert redacted["headers"] == %{"authorization" => [@marker]}
    assert redacted["form"] == "login=acme&pass=#{@marker}&to=%2B15550100"
    assert Jason.decode!(redacted["json"]) == %{"login" => "acme", "pass" => @marker}
    assert redacted["body"] == "auth=#{@marker}; echoed: Basic #{@marker}"
  end

  @tag scenario: "platform/FR-285/S2"
  test "sensitive headers and keys are masked without being named, and the rest is kept" do
    summary = %{
      "url" => "https://api.example/v1/send?token=tk-981&to=%2B15550100",
      "headers" => %{"X-Api-Key" => ["key-55"], "content-type" => ["application/json"]},
      "body" => ~s({"password":"hunter22","Login":"acme","nested":{"Token":42}})
    }

    redacted = Redact.redact(summary)

    assert redacted["url"] == "https://api.example/v1/send?token=#{@marker}&to=%2B15550100"

    assert redacted["headers"] == %{
             "X-Api-Key" => [@marker],
             "content-type" => ["application/json"]
           }

    assert Jason.decode!(redacted["body"]) == %{
             "password" => @marker,
             "Login" => "acme",
             "nested" => %{"Token" => @marker}
           }

    assert Redact.redact(%{password: "hunter22", pin: "1234", login: "acme"}, keys: ["PIN"]) ==
             %{password: @marker, pin: @marker, login: "acme"}
  end

  # Secrets are lowercase so none can hide inside the marker; four bytes is
  # the shortest the redactor masks by value.
  defp secret,
    do: string(Enum.concat([?a..?z, ?0..?9, ~c"@ /+=%:&?"]), min_length: 4, max_length: 24)

  defp filler, do: string(:printable, max_length: 40)

  # A user and password travel together only behind "Basic", which is how
  # the redactor finds them without the user being named.
  defp carried(secret, 4), do: " Basic " <> Enum.at(forms(secret), 4)
  defp carried(secret, form), do: Enum.at(forms(secret), form)

  @tag scenario: "platform/FR-285/S3"
  property "no generated body keeps a generated secret in any of its forms" do
    check all(
            secrets <- list_of(secret(), min_length: 1, max_length: 3),
            parts <- list_of(tuple({filler(), member_of([0, 1, 2, 3, 4])}), max_length: 6),
            picks <- list_of(integer(0..2), length: length(parts))
          ) do
      body =
        parts
        |> Enum.zip(picks)
        |> Enum.map_join(fn {{text, form}, pick} ->
          secret = Enum.at(secrets, rem(pick, length(secrets)))
          text <> carried(secret, form)
        end)

      out = Redact.redact(%{"body" => body, "list" => [body]}, secrets: secrets)
      text = inspect(out, limit: :infinity, printable_limit: :infinity)

      for secret <- secrets, form <- forms(secret) do
        refute String.contains?(out["body"], form), "#{inspect(form)} survived in #{text}"
      end
    end
  end
end
