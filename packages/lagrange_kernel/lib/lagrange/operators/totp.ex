defmodule Lagrange.Operators.Totp do
  @moduledoc """
  An operator's second factor.

  Codes are six digits over 30-second steps. The previous, current and next
  step are accepted, for clock drift, and a code is accepted only when its
  step is after the last one accepted, which makes each code single-use.

  The secret is stored encrypted with AES-256-GCM
  (`Plug.Crypto.MessageEncryptor`), under keys derived from
  `config :lagrange_kernel, :token_signing_secret` with the salt `"operator totp"`.
  Rotating that secret makes every stored secret unreadable, and every
  operator re-enrolls through the release commands.
  """
  @moduledoc tier: :extension

  @period 30
  @aad "operator totp"

  @doc "A new random secret, as the enrollment page shows it."
  @spec new_secret() :: binary()
  def new_secret, do: NimbleTOTP.secret()

  @doc "The `otpauth://` URI an authenticator app scans."
  @spec otpauth_uri(String.t(), binary()) :: String.t()
  def otpauth_uri(email, secret),
    do:
      NimbleTOTP.otpauth_uri("#{product()} admin:" <> to_string(email), secret, issuer: product())

  @doc "The 30-second step `unix_seconds` falls in."
  @spec step(integer()) :: integer()
  def step(unix_seconds \\ System.os_time(:second)), do: div(unix_seconds, @period)

  @doc """
  The step `code` belongs to, when it is a valid code for `secret` within one
  step of now and after `last_step`.
  """
  @spec verify(binary() | nil, String.t() | nil, integer() | nil, integer()) ::
          {:ok, integer()} | :error
  def verify(secret, code, last_step, now \\ System.os_time(:second))

  def verify(secret, code, last_step, now)
      when is_binary(secret) and is_binary(code) and byte_size(code) == 6 do
    current = step(now)

    Enum.find_value(-1..1, :error, fn offset ->
      candidate = current + offset
      expected = NimbleTOTP.verification_code(secret, time: candidate * @period)

      if after?(candidate, last_step) and Plug.Crypto.secure_compare(expected, code) do
        {:ok, candidate}
      end
    end)
  end

  def verify(_secret, _code, _last_step, _now), do: :error

  defp after?(_candidate, nil), do: true
  defp after?(candidate, last_step), do: candidate > last_step

  @doc "Encrypts a secret for storage."
  @spec encrypt(binary()) :: binary()
  def encrypt(secret) do
    {key, sign_key} = keys()
    Plug.Crypto.MessageEncryptor.encrypt(secret, @aad, key, sign_key)
  end

  @doc "Decrypts a stored secret."
  @spec decrypt(binary() | nil) :: {:ok, binary()} | :error
  def decrypt(nil), do: :error

  def decrypt(stored) do
    {key, sign_key} = keys()
    Plug.Crypto.MessageEncryptor.decrypt(stored, @aad, key, sign_key)
  end

  defp keys do
    base = Lagrange.Config.fetch_env!(:lagrange_kernel, :token_signing_secret)

    {Plug.Crypto.KeyGenerator.generate(base, "operator totp", length: 32),
     Plug.Crypto.KeyGenerator.generate(base, "operator totp signing", length: 32)}
  end

  defp product, do: Lagrange.Platform.Config.product_name()
end
