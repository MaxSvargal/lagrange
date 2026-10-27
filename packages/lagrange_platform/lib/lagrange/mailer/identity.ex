defmodule Lagrange.Mailer.Identity do
  @moduledoc """
  The one sending identity every identity email (confirmation, password reset,
  invitation) leaves under. No module that composes identity mail names an
  address of its own.

  It raises rather than defaulting, like `Lagrange.Accounts.IdentityUrl`:
  receiving servers judge the `From` domain against its SPF, DKIM and DMARC
  records, so a guessed address is mail that gets rejected. `config/runtime.exs`
  reads `IDENTITY_FROM`, so only a release never given one reaches the raise.

  The value is read at send time, so a release can change it without a rebuild.
  """

  @typedoc "A Swoosh sender: the display name and the address."
  @type t :: {String.t(), String.t()}

  @doc """
  The configured sending identity, as `Swoosh.Email.from/2` takes it.

  Raises when unset -- see the moduledoc on why this is not defaulted.
  """
  @spec from() :: t()
  def from do
    case Lagrange.Config.get_env(:lagrange_platform, :identity_from) do
      {name, address} when is_binary(name) and is_binary(address) and address != "" ->
        {name, address}

      _missing ->
        raise """
        `config :lagrange_platform, :identity_from` is not set.

        Every identity email -- confirmation, password reset, invitation --
        leaves under one configured sending identity (`accounts/FR-006`), and
        there is no address this platform may guess: a `From` domain whose SPF,
        DKIM and DMARC records do not authorize the sender is what receiving
        servers reject.

        Set it in `config/runtime.exs` from the environment, e.g.

            config :lagrange_platform,
              identity_from:
                Lagrange.Mailer.Identity.parse(
                  System.get_env("IDENTITY_FROM") ||
                    raise("Missing environment variable `IDENTITY_FROM`!")
                )

        `IDENTITY_FROM` is written as `Name <address>`, e.g.
        `Product <noreply@example.com>`.
        """
    end
  end

  @doc """
  Parses an `IDENTITY_FROM` value -- `Name <address>`, or a bare address,
  either one optionally wrapped in the quotes an env file needs for `<`.
  """
  @spec parse(String.t()) :: t()
  def parse(value) when is_binary(value) do
    value = unquote_value(String.trim(value))

    case Regex.run(~r/\A\s*(.*?)\s*<\s*([^>\s]+)\s*>\s*\z/, value) do
      [_whole, "", address] -> {address, address}
      [_whole, name, address] -> {name, address}
      nil -> {String.trim(value), String.trim(value)}
    end
  end

  # `docker --env-file` keeps the quotes a shell or systemd would strip, and a
  # quote left in the address is mail that never arrives.
  defp unquote_value(<<q, rest::binary>> = value) when q in [?", ?'] do
    case String.ends_with?(rest, <<q>>) and byte_size(rest) > 0 do
      true -> binary_part(rest, 0, byte_size(rest) - 1)
      false -> value
    end
  end

  defp unquote_value(value), do: value
end
