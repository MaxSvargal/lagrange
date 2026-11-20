defmodule Lagrange.Http.Redact do
  @moduledoc """
  Masks secrets in what the platform records about an outside call
  (`platform/FR-285`): each named secret in its plain, URL-encoded and
  Base64 forms, HTTP Basic and Bearer credentials, and the value of every
  sensitive header or key in maps, JSON text, form bodies and query strings.
  A masked value becomes `#{inspect("[REDACTED]")}`; the rest stays as it was.

  Pure: no process, no configuration.
  """
  @moduledoc tier: :public

  @marker "[REDACTED]"
  @min_secret 4

  @keys ~w(password passwd secret token api_key apikey access_token refresh_token client_secret)
  @headers ~w(authorization proxy-authorization cookie set-cookie x-api-key)

  @typedoc "`secrets:` values to mask in every form; `keys:` extra sensitive keys."
  @type option :: {:secrets, [String.t()]} | {:keys, [String.t()]}

  @doc "The marker a masked value is replaced with."
  @spec marker() :: String.t()
  def marker, do: @marker

  @doc """
  `term` with every secret and every sensitive key's value masked. Secrets
  shorter than #{@min_secret} bytes are not masked by value; the key rules
  still apply.
  """
  @spec redact(term(), [option()]) :: term()
  def redact(term, opts \\ []) do
    keys = Enum.map(@keys ++ @headers ++ Keyword.get(opts, :keys, []), &String.downcase/1)
    needles = opts |> Keyword.get(:secrets, []) |> needles()
    walk(term, %{keys: MapSet.new(keys), needles: needles, pairs: pairs(keys)})
  end

  defp walk(text, rules) when is_binary(text), do: text(text, rules)

  defp walk(%{__struct__: _} = struct, rules) do
    struct
    |> Map.from_struct()
    |> Map.new(fn {key, value} -> {key, walk(value, rules)} end)
    |> then(&Map.merge(struct, &1))
  end

  defp walk(map, rules) when is_map(map) do
    Map.new(map, fn {key, value} ->
      if sensitive?(key, rules), do: {key, mask(value)}, else: {key, walk(value, rules)}
    end)
  end

  defp walk([{key, _value} | _rest] = list, rules) when is_atom(key) or is_binary(key) do
    Enum.map(list, fn
      {key, value} = pair when is_atom(key) or is_binary(key) ->
        if sensitive?(key, rules), do: {key, mask(value)}, else: walk_pair(pair, rules)

      other ->
        walk(other, rules)
    end)
  end

  defp walk(list, rules) when is_list(list), do: Enum.map(list, &walk(&1, rules))

  defp walk(tuple, rules) when is_tuple(tuple),
    do: tuple |> Tuple.to_list() |> Enum.map(&walk(&1, rules)) |> List.to_tuple()

  defp walk(other, _rules), do: other

  defp walk_pair({key, value}, rules), do: {key, walk(value, rules)}

  defp sensitive?(key, rules) when is_atom(key) or is_binary(key),
    do: MapSet.member?(rules.keys, key |> to_string() |> String.downcase())

  defp sensitive?(_key, _rules), do: false

  defp mask(values) when is_list(values), do: Enum.map(values, fn _value -> @marker end)
  defp mask(_value), do: @marker

  defp text(text, rules) do
    text =
      Enum.reduce(rules.pairs, text, fn {regex, replacement}, acc ->
        Regex.replace(regex, acc, replacement)
      end)

    # The schemes as clients send them; matching "basic" in any case would
    # mask the word after every "basic" in a provider's prose.
    text = Regex.replace(~r/\b(Basic|Bearer)\s+[A-Za-z0-9+\/=._~-]+/, text, "\\1 #{@marker}")
    Enum.reduce(rules.needles, text, &String.replace(&2, &1, @marker))
  end

  # Form, query and JSON pairs whose key is sensitive, and header lines.
  defp pairs(keys) do
    alternation = keys |> Enum.uniq() |> Enum.map_join("|", &Regex.escape/1)

    [
      {Regex.compile!(~S/((?:^|[?&;\s])(?:/ <> alternation <> ~S/)=)[^&#;\s]*/, "i"),
       "\\1" <> @marker},
      {Regex.compile!(~S/("(?:/ <> alternation <> ~S/)"\s*:\s*)"(?:[^"\\]|\\.)*"/, "i"),
       "\\1\"" <> @marker <> "\""},
      {Regex.compile!(~S/("(?:/ <> alternation <> ~S/)"\s*:\s*)(?!["\[{])[^,}\]\s]+/, "i"),
       "\\1\"" <> @marker <> "\""},
      {Regex.compile!(~S/((?:^|\n)(?:/ <> alternation <> ~S/):[ \t]*)[^\r\n]*/, "i"),
       "\\1" <> @marker}
    ]
  end

  # Every form of every secret long enough to mask, longest first, so a
  # shorter form never splits a longer one.
  defp needles(secrets) do
    secrets
    |> Enum.filter(&(is_binary(&1) and byte_size(&1) >= @min_secret))
    |> Enum.flat_map(&forms/1)
    |> Enum.uniq()
    |> Enum.sort_by(&byte_size/1, :desc)
  end

  defp forms(secret) do
    [
      secret,
      URI.encode_www_form(secret),
      URI.encode(secret),
      URI.encode(secret, &URI.char_unreserved?/1),
      Base.encode64(secret),
      Base.encode64(secret, padding: false),
      Base.url_encode64(secret),
      Base.url_encode64(secret, padding: false)
    ]
  end
end
