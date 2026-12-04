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

  Every reason passes through `Lagrange.Mailer.Smtp.redact/2`, which removes
  the password and its base64 forms.
  """
  @moduledoc tier: :public

  use Swoosh.Adapter, required_config: []

  alias Lagrange.Mailer.Smtp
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
  Maps a `Swoosh.Adapters.SMTP` answer to the relay's delivery verdict, over
  `Lagrange.Mailer.Smtp.classify/1`.

  Total: an answer it does not know is unreachable, the retried verdict.
  """
  @spec verdict(term()) :: outcome()
  def verdict(answer) do
    case Smtp.classify(answer) do
      {:accepted, _text} ->
        {:ok, %{}}

      {:login, :auth_failed, _text} ->
        {:error, {:refused, :auth_failed, "the relay refused the login"}}

      {:login, code, text} ->
        {:error, {:refused, code, text}}

      {:permanent, code, text} ->
        {:error, {:refused, code, text}}

      {:transient, reason} ->
        {:error, {:unreachable, reason}}
    end
  end

  @doc "`Lagrange.Mailer.Smtp.redact/2`."
  @spec redact(term(), keyword()) :: term()
  defdelegate redact(term, settings), to: Smtp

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
