defmodule Lagrange.Mailer.Smtp do
  @moduledoc """
  The one mapping of gen_smtp answers, shared by the host relay
  (`accounts/FR-085`) and the organization SMTP provider (`platform/FR-308`),
  and the redaction of a login from what either reports.
  """
  @moduledoc tier: :public

  alias Lagrange.Integrations.{Failure, Receipt}

  @typedoc """
  An answer classified: accepted with the reply text, a refused login, any
  other 5xx refusal, or transient (a 4xx reply, a dropped connection, a TLS
  error, a timeout).
  """
  @type class ::
          {:accepted, String.t()}
          | {:login, 530 | 535 | :auth_failed, String.t()}
          | {:permanent, non_neg_integer(), String.t()}
          | {:transient, term()}

  @login_codes [530, 535]

  @doc "Classifies a `Swoosh.Adapters.SMTP` answer. Total: what it does not know is transient."
  @spec classify(term()) :: class()
  def classify({:ok, reply}), do: {:accepted, reply_text(reply)}

  def classify({:error, {_type, {:permanent_failure, _host, :auth_failed}}}),
    do: {:login, :auth_failed, "the server refused the login"}

  def classify({:error, {_type, {:permanent_failure, _host, message}}}) when is_binary(message) do
    case reply(message) do
      {code, text} when code in @login_codes -> {:login, code, text}
      {code, text} when code >= 500 -> {:permanent, code, text}
      {code, text} -> {:transient, {:temporary, code, text}}
      nil -> {:permanent, 554, String.trim(message)}
    end
  end

  def classify({:error, {_type, {:permanent_failure, _host, other}}}),
    do: {:permanent, 554, inspect(other)}

  def classify({:error, {_type, {:temporary_failure, _host, message}}}) when is_binary(message) do
    case reply(message) do
      {code, text} -> {:transient, {:temporary, code, text}}
      nil -> {:transient, {:temporary, nil, String.trim(message)}}
    end
  end

  def classify({:error, {_type, {:temporary_failure, _host, other}}}),
    do: {:transient, {:temporary, nil, inspect(other)}}

  def classify({:error, {_type, {:network_failure, _host, reason}}}), do: {:transient, reason}
  def classify({:error, reason}), do: {:transient, reason}
  def classify(other), do: {:transient, {:unrecognized, other}}

  @doc """
  A provider's answer (`platform/FR-308`): the reply as the receipt, a refused
  login as a failure needing a person, other 5xx as permanent, the rest as
  transient.
  """
  @spec verdict(term()) :: {:ok, Receipt.t()} | {:error, Failure.t()}
  def verdict(answer) do
    case classify(answer) do
      {:accepted, text} ->
        {:ok, %Receipt{external_id: text, status: :accepted}}

      {:login, code, text} ->
        {:error, %Failure{reason: line(code, text), permanent?: true, needs_person?: true}}

      {:permanent, code, text} ->
        {:error, %Failure{reason: line(code, text), permanent?: true}}

      {:transient, {:temporary, code, text}} ->
        {:error, %Failure{reason: line(code, text)}}

      {:transient, reason} ->
        {:error, %Failure{reason: inspect(reason)}}
    end
  end

  defp line(code, text) when is_integer(code), do: "#{code} #{text}"
  defp line(_code, text), do: text

  defp reply_text(reply) when is_list(reply), do: reply |> List.to_string() |> reply_text()

  defp reply_text(reply) when is_binary(reply) do
    reply
    |> String.trim()
    |> String.replace(~r/\A[2-5]\d\d[ -]?/, "")
    |> String.replace(~r/\A[245]\.\d{1,3}\.\d{1,3}\s+/, "")
  end

  defp reply_text(reply), do: inspect(reply)

  defp reply(message) do
    case Regex.run(~r/\A\s*([2-5]\d\d)[ -]?(.*)\z/s, message) do
      [_all, code, text] -> {String.to_integer(code), String.trim(text)}
      nil -> nil
    end
  end

  @doc """
  Replaces the password, its base64 form and the AUTH PLAIN and LOGIN
  encodings with `[redacted]` in every string of `term`. `settings` holds
  `:username` and `:password`.
  """
  @spec redact(term(), keyword() | map()) :: term()
  def redact(term, settings) do
    case secrets(settings[:username], settings[:password]) do
      [] -> term
      secrets -> scrub(term, secrets)
    end
  end

  @doc "The forms of a login that may appear on the wire, longest first."
  @spec secrets(String.t() | nil, String.t() | nil) :: [String.t()]
  def secrets(username, password) do
    username = to_string(username || "")

    if is_binary(password) and String.trim(password) != "" do
      [
        Base.encode64(<<0, username::binary, 0, password::binary>>),
        Base.encode64(<<0, 0, password::binary>>),
        Base.encode64("#{username}:#{password}"),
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
end
