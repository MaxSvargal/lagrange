defmodule Lagrange.Mailer.UnisenderGo.Credential do
  @moduledoc """
  The one reader of the mail provider's credential and endpoint.

  `config/runtime.exs` reads `UNISENDER_GO_API_KEY` and `UNISENDER_GO_ENDPOINT`
  at boot and sets them under this module's key only when they are set, so an
  unconfigured node has no key at all. Export the variable; an inline
  `VAR=... mix ...` lands in world-readable argv.

  Same shape as the host's other API credentials. The endpoint is overridable
  because a key is bound to its account's data centre (`goapi`, `go1`, `go2`)
  and the wrong host answers 401, like a wrong key.

  `key/0` answers `{:ok, key}` or `:error`. `redact/1` is for callers recording
  why a send failed: a transport error carries the request headers, and an
  unredacted one in `oban_jobs` would leak the key.
  """

  @typedoc "What a caller may hold: the key, or the fact that there is none."
  @type t :: {:ok, String.t()} | :error

  # The data centre the owner named. Overridable -- see the moduledoc.
  @default_endpoint "https://go2.unisender.ru/ru/transactional/api/v1"

  # The variable's name is spelled in exactly one module under `apps/`, this
  # one. Callers wanting it for an operator message call `key_variable/0`.
  @key_variable "UNISENDER_GO_API_KEY"

  @doc """
  The environment variable the credential is read from, for operator-facing
  messages.
  """
  @spec key_variable() :: String.t()
  def key_variable, do: @key_variable

  @doc """
  Whether the mail provider is configured.
  """
  @spec configured?() :: boolean()
  def configured?, do: match?({:ok, _key}, key())

  @doc """
  The credential, if there is one.

  A blank string is not a credential, so an empty export reads as
  misconfiguration rather than an outage.
  """
  @spec key() :: t()
  def key do
    case setting(:key) do
      value when is_binary(value) ->
        case String.trim(value) do
          "" -> :error
          trimmed -> {:ok, trimmed}
        end

      _absent ->
        :error
    end
  end

  @doc """
  The API base URL, without a trailing slash.
  """
  @spec endpoint() :: String.t()
  def endpoint do
    case setting(:endpoint) do
      value when is_binary(value) ->
        case String.trim(value) do
          "" -> @default_endpoint
          trimmed -> String.trim_trailing(trimmed, "/")
        end

      _absent ->
        @default_endpoint
    end
  end

  @doc """
  Replaces the credential wherever it appears in `term`'s inspected form.

  Inspecting rather than walking known shapes, because request headers sit
  nested deep inside transport error structs.
  """
  @spec redact(term()) :: String.t()
  def redact(term) do
    inspected = inspect(term, limit: :infinity, printable_limit: :infinity)

    case key() do
      {:ok, secret} -> String.replace(inspected, secret, "[REDACTED]")
      :error -> inspected
    end
  end

  @doc "The credential's row of the name table (`platform/FR-084`)."
  @spec config_keys() :: {atom(), module(), keyword()}
  def config_keys do
    {:lagrange_kernel, __MODULE__,
     [
       key: [type: :string, variable: @key_variable],
       endpoint: [type: :string, variable: "UNISENDER_GO_ENDPOINT"]
     ]}
  end

  defp setting(name) do
    :lagrange_kernel
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(name)
  end
end
