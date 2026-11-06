defmodule Lagrange.Mailer.UnisenderGo do
  @moduledoc """
  The `Swoosh.Adapter` for Unisender Go's transactional Web API, so a test
  replaces the provider at the library's own seam.

  HTTP 200 means accepted, not delivered: a recipient in the body's
  `failed_emails` was not delivered to. `temporary_unavailable` is a rejection
  about the mailbox, and re-POSTing it earns a reputation penalty.

  ## Four answers

  - `{:ok, %{id: job_id}}` — accepted, and the recipient is not in
    `failed_emails`.
  - `{:error, {:rejected_recipient, address, verdict}}` — 200, recipient
    rejected.
  - `{:error, {:refused, code, message}}` — 400/401/403/413, or a 200 whose body
    says `"status": "error"`. `code` is the HTTP status, or `:not_configured`
    when there is no credential, in which case nothing is dialled.
  - `{:error, {:unreachable, reason}}` — 429, 5xx, an undecodable body, a
    transport error, a timeout.

  A rejected recipient and a refusal of the request end the job
  (`{:cancel, _}` in `Lagrange.Accounts.IdentityMail`); a refusal with code 401,
  403 or `:not_configured` is the credential's and is held for the operator
  (`accounts/FR-009`); only the unreachable answer is retried. The provider's daily limit is the fourth answer
  with the reason `{:limited, status, message}` (`accounts/FR-036`): waiting
  changes it, so it is not a refusal, and retrying at once cannot.

  Link and read tracking are off: a click-tracking redirect would hide the
  confirmation link the user should be able to verify.

  The credential comes from `Lagrange.Mailer.UnisenderGo.Credential`. Every failure
  `reason` goes through `Credential.redact/1`, because a transport error carries
  the request headers and the key travels in `X-API-KEY`.
  """
  @moduledoc tier: :public

  use Swoosh.Adapter, required_config: []

  alias Lagrange.Json
  alias Lagrange.Mailer.UnisenderGo.Credential
  alias Swoosh.Email

  @typedoc "What `deliver/2` answers. See the moduledoc."
  @type outcome ::
          {:ok, %{id: String.t() | nil}}
          | {:error, {:rejected_recipient, String.t(), String.t()}}
          | {:error, {:refused, non_neg_integer() | :not_configured, String.t()}}
          | {:error, {:unreachable, term()}}

  # The operator's problem, not the provider's, so not `:unreachable`.
  @refusals [400, 401, 403, 413]

  # The body `code` of the daily-limit answer (HTTP 403 in the report, BUG-016).
  @limit_codes [1599]

  @impl Swoosh.Adapter
  @spec deliver(Email.t(), keyword()) :: outcome()
  def deliver(%Email{} = email, _config) do
    case Credential.key() do
      {:ok, key} ->
        email
        |> post(key)
        |> interpret(email)

      :error ->
        {:error,
         {:refused, :not_configured,
          "`#{Credential.key_variable()}` is not set, so no message was sent. " <>
            "See `Lagrange.Mailer.UnisenderGo.Credential`."}}
    end
  end

  defp post(%Email{} = email, key) do
    Swoosh.ApiClient.post(
      Credential.endpoint() <> "/email/send.json",
      [{"X-API-KEY", key}, {"Content-Type", "application/json"}],
      # Encoded here: `Swoosh.ApiClient` passes the body through untouched, and
      # a map raises `not an iodata term`.
      Jason.encode!(%{"message" => message(email)}),
      email
    )
  rescue
    # A raise here would roll back the registration transaction; an unusable
    # transport is unreachable, the retryable answer.
    exception -> {:error, exception}
  end

  @doc """
  The provider's `message` object for `email`.

  Public so a stub can assert on the request body.
  """
  @spec message(Email.t()) :: map()
  def message(%Email{} = email) do
    {from_name, from_address} = email.from

    %{
      "recipients" => Enum.map(email.to, fn {name, address} -> recipient(name, address) end),
      "subject" => email.subject,
      "body" => body(email),
      "from_email" => from_address,
      "from_name" => from_name,
      "track_links" => 0,
      "track_read" => 0
    }
    |> maybe_put("reply_to", reply_to(email))
    |> maybe_put("headers", headers(email))
    |> maybe_put("global_language", email.provider_options[:global_language])
  end

  defp recipient(name, address) do
    case name do
      blank when blank in [nil, ""] -> %{"email" => address}
      name -> %{"email" => address, "substitutions" => %{"to_name" => name}}
    end
  end

  # Each part is sent only when it exists: the provider counts `""` as a part.
  defp body(%Email{} = email) do
    %{}
    |> maybe_put("html", email.html_body)
    |> maybe_put("plaintext", email.text_body)
  end

  defp reply_to(%Email{reply_to: {_name, address}}), do: address
  defp reply_to(%Email{}), do: nil

  defp headers(%Email{headers: headers}) when map_size(headers) == 0, do: nil
  defp headers(%Email{headers: headers}), do: headers

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, _key, ""), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  # --- the response, which is where the requirement lives ---------------------

  defp interpret({:ok, 200, _headers, payload}, %Email{} = email) do
    case Json.decode_object(payload) do
      {:ok, %{"status" => "error"} = decoded} ->
        {:error, refusal(200, decoded)}

      {:ok, decoded} ->
        accepted(decoded, email)

      :error ->
        # Neither a confirmed delivery nor a refusal, so retry.
        {:error, {:unreachable, {:undecodable, Credential.redact(payload)}}}
    end
  end

  defp interpret({:ok, status, _headers, payload}, _email) when status in @refusals do
    {:error, refusal(status, payload)}
  end

  defp interpret({:ok, status, _headers, payload}, _email) do
    {:error, {:unreachable, {:status, status, Credential.redact(payload)}}}
  end

  defp interpret({:error, reason}, _email) do
    {:error, {:unreachable, {:transport, Credential.redact(reason)}}}
  end

  # Not a `raise`: any input maps to one of the four answers.
  defp interpret(other, _email) do
    {:error, {:unreachable, {:unrecognized, Credential.redact(other)}}}
  end

  defp refusal(status, payload) do
    message = message_of(payload)

    if limited?(payload),
      do: {:unreachable, {:limited, status, message}},
      else: {:refused, status, message}
  end

  defp limited?(payload) do
    case Json.decode_object(payload) do
      {:ok, %{"code" => code}} -> code_of(code) in @limit_codes
      _other -> false
    end
  end

  defp code_of(code) when is_integer(code), do: code

  defp code_of(code) when is_binary(code) do
    case Integer.parse(code) do
      {number, ""} -> number
      _other -> nil
    end
  end

  defp code_of(_code), do: nil

  defp accepted(decoded, %Email{} = email) do
    failed = Map.get(decoded, "failed_emails") || %{}

    email.to
    |> Enum.map(fn {_name, address} -> address end)
    |> Enum.find_value(fn address ->
      case Map.get(failed, address) do
        nil -> nil
        verdict -> {:error, {:rejected_recipient, address, to_string(verdict)}}
      end
    end)
    |> case do
      nil -> {:ok, %{id: Map.get(decoded, "job_id")}}
      rejection -> rejection
    end
  end

  # The provider's own words where there are any, for the operator.
  defp message_of(payload) do
    case Json.decode_object(payload) do
      {:ok, decoded} ->
        decoded
        |> Map.get("message")
        |> case do
          message when is_binary(message) and message != "" -> message
          _absent -> Credential.redact(decoded)
        end

      :error ->
        Credential.redact(payload)
    end
  end
end
