defmodule Lagrange.Mailer.Relay do
  @moduledoc """
  The `Swoosh.Adapter` for the host's own SMTP relay, sending with a login
  over `Swoosh.Adapters.SMTP` (`accounts/FR-085`).

  Its settings sit under `config :lagrange_kernel, Lagrange.Mailer.Relay`:
  `host`, `port`, `username` and `password`, read from
  `LAGRANGE_MAIL_RELAY_HOST`, `LAGRANGE_MAIL_RELAY_PORT`,
  `LAGRANGE_MAIL_RELAY_USERNAME` and `LAGRANGE_MAIL_RELAY_PASSWORD`.

  ## Answers

  - `{:ok, %{}}` - the relay accepted the message for every recipient.
  - `{:error, {:refused, code, text}}` - a 5xx reply, or `:not_configured`
    when there is no password (nothing is dialled), or `:auth_failed` when the
    relay refused the login. Not retried (`accounts/FR-009`).
  - `{:error, {:unreachable, reason}}` - a 4xx reply, a refused or dropped
    connection, a timeout. Retried by the outbox; gen_smtp's own retries are
    off.

  Every reason passes through `redact/2`, which removes the password and its
  base64 forms.
  """
  @moduledoc tier: :public

  use Swoosh.Adapter, required_config: []

  alias Swoosh.Adapters.SMTP
  alias Swoosh.Email

  @password_variable "LAGRANGE_MAIL_RELAY_PASSWORD"

  @typedoc "What `deliver/2` answers. See the moduledoc."
  @type outcome ::
          {:ok, map()}
          | {:error, {:refused, non_neg_integer() | :not_configured | :auth_failed, String.t()}}
          | {:error, {:unreachable, term()}}

  @doc "The variable the relay password is read from, for operator messages."
  @spec password_variable() :: String.t()
  def password_variable, do: @password_variable

  @doc "Whether a non-blank password is configured."
  @spec configured?() :: boolean()
  def configured?, do: present?(settings()[:password])

  @impl Swoosh.Adapter
  @spec deliver(Email.t(), keyword()) :: outcome()
  def deliver(%Email{} = email, config) do
    settings = Keyword.merge(settings(), Keyword.drop(config, [:adapter]))

    if present?(settings[:password]) do
      email
      |> send_through(settings)
      |> verdict()
      |> redact(settings)
    else
      {:error,
       {:refused, :not_configured, "`#{@password_variable}` is not set, so no message was sent."}}
    end
  end

  defp send_through(email, settings) do
    SMTP.deliver(email,
      relay: to_string(settings[:host] || "127.0.0.1"),
      port: port(settings[:port]),
      username: to_string(settings[:username] || ""),
      password: settings[:password],
      auth: :always,
      tls: :never,
      ssl: false,
      no_mx_lookups: true,
      retries: 0
    )
  rescue
    exception -> {:error, {:exception, exception}}
  catch
    kind, reason -> {:error, {kind, reason}}
  end

  @doc """
  Maps a `Swoosh.Adapters.SMTP` answer to the platform's delivery verdict.

  Total: an answer it does not know is unreachable, the retried verdict.
  """
  @spec verdict(term()) :: outcome()
  def verdict({:ok, _receipt}), do: {:ok, %{}}

  def verdict({:error, {_type, {:permanent_failure, _host, message}}}),
    do: permanent(message)

  def verdict({:error, {_type, {:temporary_failure, _host, message}}}),
    do: temporary(message)

  def verdict({:error, {_type, {:network_failure, _host, reason}}}),
    do: {:error, {:unreachable, reason}}

  def verdict({:error, reason}), do: {:error, {:unreachable, reason}}
  def verdict(other), do: {:error, {:unreachable, {:unrecognized, other}}}

  defp permanent(message) when is_binary(message) do
    case reply(message) do
      {code, text} when code >= 500 -> {:error, {:refused, code, text}}
      {code, text} -> {:error, {:unreachable, {:temporary, code, text}}}
      nil -> {:error, {:refused, 554, String.trim(message)}}
    end
  end

  defp permanent(:auth_failed),
    do: {:error, {:refused, :auth_failed, "the relay refused the login"}}

  defp permanent(other), do: {:error, {:refused, 554, inspect(other)}}

  defp temporary(message) when is_binary(message) do
    case reply(message) do
      {code, text} -> {:error, {:unreachable, {:temporary, code, text}}}
      nil -> {:error, {:unreachable, {:temporary, nil, String.trim(message)}}}
    end
  end

  defp temporary(other), do: {:error, {:unreachable, {:temporary, nil, inspect(other)}}}

  defp reply(message) do
    case Regex.run(~r/\A\s*([2-5]\d\d)[ -]?(.*)\z/s, message) do
      [_all, code, text] -> {String.to_integer(code), String.trim(text)}
      nil -> nil
    end
  end

  @doc """
  Replaces the password, its base64 form and the AUTH PLAIN and LOGIN
  encodings with `[redacted]` in every string of `term`.
  """
  @spec redact(term(), keyword()) :: term()
  def redact(term, settings) do
    case secrets(settings) do
      [] -> term
      secrets -> scrub(term, secrets)
    end
  end

  defp secrets(settings) do
    password = settings[:password]
    username = to_string(settings[:username] || "")

    if present?(password) do
      [
        Base.encode64(<<0, username::binary, 0, password::binary>>),
        Base.encode64(<<0, 0, password::binary>>),
        Base.encode64(password),
        password
      ]
    else
      []
    end
  end

  defp scrub(binary, secrets) when is_binary(binary),
    do: Enum.reduce(secrets, binary, &String.replace(&2, &1, "[redacted]"))

  defp scrub(list, secrets) when is_list(list) do
    if List.ascii_printable?(list) and list != [],
      do: list |> List.to_string() |> scrub(secrets),
      else: Enum.map(list, &scrub(&1, secrets))
  end

  defp scrub(tuple, secrets) when is_tuple(tuple),
    do: tuple |> Tuple.to_list() |> Enum.map(&scrub(&1, secrets)) |> List.to_tuple()

  defp scrub(%{__struct__: _} = struct, secrets), do: scrub(inspect(struct), secrets)

  defp scrub(map, secrets) when is_map(map),
    do: Map.new(map, fn {key, value} -> {key, scrub(value, secrets)} end)

  defp scrub(other, _secrets), do: other

  defp port(port) when is_integer(port), do: port
  defp port(port) when is_binary(port), do: String.to_integer(String.trim(port))
  defp port(_absent), do: 587

  defp present?(value), do: is_binary(value) and String.trim(value) != ""

  @doc false
  @spec config_keys() :: {atom(), module(), keyword()}
  def config_keys do
    {:lagrange_kernel, __MODULE__,
     [
       host: [type: :string, variable: "LAGRANGE_MAIL_RELAY_HOST", default: "127.0.0.1"],
       port: [
         type: :pos_integer,
         variable: "LAGRANGE_MAIL_RELAY_PORT",
         default: 587,
         parse: &String.to_integer/1
       ],
       username: [type: :string, variable: "LAGRANGE_MAIL_RELAY_USERNAME"],
       password: [type: :string, variable: @password_variable]
     ]}
  end

  defp settings, do: Lagrange.Config.get_env(:lagrange_kernel, __MODULE__, [])
end
