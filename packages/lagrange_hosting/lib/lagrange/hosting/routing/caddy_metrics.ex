defmodule Lagrange.Hosting.Routing.CaddyMetrics do
  @moduledoc """
  Reads one counter, per hostname, out of Caddy's Prometheus exposition
  text.

  A hand-written parser rather than a Prometheus client library: this
  reads one metric name, so a small parser scoped to it is smaller than
  the dependency and, more importantly, can be made to fail in the one
  direction that is safe here. A general client returns what it found;
  this refuses when what it found is not what it was looking for.

  A counter, not a timestamp or a gauge: a counter tolerates a missed
  observation, losing resolution but not the fact that traffic happened.
  The alternative, an in-flight gauge, reads zero for a sandbox that
  served a request moments ago and is now idle -- indistinguishable from
  actually being idle.

  Every ambiguity is an error, never an empty map. The caller decides
  whether the platform keeps paying for a sandbox, and the absence of a
  number is the input that stops one, so this never says "no hosts had
  traffic" when what happened is "could not tell":

  | Return | Means |
  |---|---|
  | `{:error, :unparseable}` | nothing in the body parsed as an exposition sample -- an HTML error page, a truncated read, an empty body, or a sample with a non-numeric value |
  | `{:error, :metric_absent}` | the body parsed and does not carry `caddy_http_requests_total` at all -- ordinarily a proxy that has served no request since its last reload, completed elsewhere as a quiet, non-authoritative pass |
  | `{:error, :host_label_absent}` | the metric is there and no series carries a `host` label -- per-host metrics are a Caddy configuration option, not a default |
  | `{:ok, map}` | at least one hostname, with its counter |

  One exclusion inside a host's sum: a request the edge answered from a
  stored crawler file reached no sandbox and is not activity. `activity/1`
  states that rule.

  This couples the platform to a metric shape it does not version; an
  integration test asserts the parse against a real proxy so a breaking
  Caddy change fails in CI.

  Summed per host, across every other label (`code`, `method`,
  `handler`): the sum, less the crawler exclusion above, is the host's
  request count, which is safe for the only question asked of it --
  "is this larger than last time".
  """

  # The counter Caddy exposes per server, and the label per-host metrics add.
  # Configurable: a Caddy that renames either is a deployment fact, and a
  # rename should be a config change rather than a release.
  @metric "caddy_http_requests_total"
  @host_label "host"

  # The handler label, and the handler whose series are never activity: the
  # crawler leg `Lagrange.Hosting.Routing.CaddyClient.route_config/4` installs.
  @handler_label "handler"
  @edge_answer_handler "static_response"

  @typedoc "Hostname to its cumulative request count, as the proxy reports it."
  @type counts :: %{optional(String.t()) => number()}

  @typedoc "Why no counts could be read. Never means \"no traffic\" -- see the moduledoc."
  @type refusal :: :unparseable | :metric_absent | :host_label_absent

  @doc """
  Parses `text` into `{:ok, %{hostname => count}}`, or refuses.

  Never returns `{:ok, %{}}`: an empty result is a refusal, because a caller
  cannot tell an empty map from a quiet interval and would stop sandboxes on
  the difference.
  """
  @spec parse(term(), keyword()) :: {:ok, counts()} | {:error, refusal()}
  def parse(text, opts \\ [])

  def parse(text, opts) when is_binary(text) do
    metric = Keyword.get(opts, :metric, metric())
    label = Keyword.get(opts, :host_label, host_label())

    text
    |> String.split("\n")
    |> Enum.reduce_while({:no_samples, %{}}, fn line, state ->
      accumulate(classify(String.trim(line), metric, label), state)
    end)
    |> verdict()
  end

  def parse(_not_text, _opts), do: {:error, :unparseable}

  defp accumulate(:ignore, state), do: {:cont, state}
  defp accumulate(:sample, {seen, acc}), do: {:cont, {promote(seen, :samples), acc}}
  defp accumulate(:metric_without_host, {seen, acc}), do: {:cont, {promote(seen, :metric), acc}}

  # ⚠️ Halts the parse rather than skipping the line: skipping under-counts a
  # host, and under-counting is the direction that stops a sandbox.
  defp accumulate(:malformed, _state), do: {:halt, :unparseable}

  defp accumulate({:count, host, handler, value}, {_seen, acc}) do
    by_handler = Map.get(acc, host, %{})
    by_handler = Map.update(by_handler, handler, value, &(&1 + value))
    {:cont, {:counted, Map.put(acc, host, by_handler)}}
  end

  defp verdict(:unparseable), do: {:error, :unparseable}
  defp verdict({:counted, counts}), do: {:ok, Map.new(counts, &activity/1)}
  defp verdict({:metric, _acc}), do: {:error, :host_label_absent}
  defp verdict({:samples, _acc}), do: {:error, :metric_absent}
  defp verdict({:no_samples, _acc}), do: {:error, :unparseable}

  # Rank, so that the strongest fact observed anywhere in the body wins:
  # having seen the metric with a host beats having seen the metric at all,
  # which beats having seen any well-formed sample at all.
  defp promote(:counted, _), do: :counted
  defp promote(:metric, :samples), do: :metric
  defp promote(_seen, next), do: next

  defp classify("", _metric, _label), do: :ignore
  defp classify("#" <> _comment, _metric, _label), do: :ignore

  defp classify(line, metric, label) do
    case split_sample(line) do
      :error ->
        :ignore

      # ⚠️ Another metric's sample is evidence that the body is an exposition, so
      # its value must parse as a number, or prose reads as `:metric_absent`
      # rather than `:unparseable`.
      {name, _labels, raw_value} when name != metric ->
        case number(raw_value) do
          {:ok, _value} -> :sample
          :error -> :ignore
        end

      {_name, labels, raw_value} ->
        host_sample(label_value(labels, label), labels, raw_value)
    end
  end

  defp host_sample(nil, _labels, _raw_value), do: :metric_without_host

  defp host_sample(host, labels, raw_value),
    do: counted(host, label_value(labels, @handler_label), raw_value)

  defp counted(host, handler, raw_value) do
    case number(raw_value) do
      {:ok, value} -> {:count, host, handler, value}
      :error -> :malformed
    end
  end

  # ⚠️ Crawler answers reached no sandbox; their `static_response` series
  # never count. Caddy labels a request with its route's first handler, so
  # the crawler leg is a route of its own (`CaddyClient.route_set/1`).
  #
  # A host whose only series is the crawler answer stays in the map at zero.
  defp activity({host, by_handler}) do
    counted = Map.delete(by_handler, @edge_answer_handler)
    {host, counted |> Map.values() |> Enum.sum()}
  end

  # `name{labels} value [timestamp]` or `name value [timestamp]`. The value is
  # the first whitespace-separated field after the closing brace, because an
  # exposition line may carry a trailing timestamp.
  defp split_sample(line) do
    case String.split(line, "{", parts: 2) do
      [name, rest] -> with_labels(name, rest)
      [bare] -> without_labels(bare)
    end
  end

  defp with_labels(name, rest) do
    name = String.trim(name)

    with true <- metric_name?(name),
         [labels, tail] <- String.split(rest, "}", parts: 2),
         [value | _timestamp] <- String.split(String.trim(tail), ~r/\s+/, trim: true) do
      {name, labels, value}
    else
      _not_a_sample -> :error
    end
  end

  defp without_labels(bare) do
    case String.split(bare, ~r/\s+/, trim: true) do
      [name, value | _timestamp] ->
        if metric_name?(name), do: {name, "", value}, else: :error

      _not_a_sample ->
        :error
    end
  end

  # ⚠️ Prometheus's name grammar separates "not an exposition" from "no metric of
  # ours": without it a proxy's 502 HTML page parses as a sample and reports
  # `:metric_absent`, sending the operator to the wrong place.
  defp metric_name?(name), do: Regex.match?(~r/^[a-zA-Z_:][a-zA-Z0-9_:]*$/, name)

  # Prometheus label values are quoted and may contain escaped quotes and
  # commas, so this walks the pairs rather than splitting on `,`.
  defp label_value(labels, label) do
    ~r/(^|,)\s*#{Regex.escape(label)}\s*=\s*"((?:[^"\\]|\\.)*)"/
    |> Regex.run(labels, capture: :all_but_first)
    |> case do
      [_leading, value] -> unescape(value)
      _absent -> nil
    end
  end

  defp unescape(value) do
    value
    |> String.replace("\\\"", "\"")
    |> String.replace("\\n", "\n")
    |> String.replace("\\\\", "\\")
  end

  # ⚠️ Integer first, and `NaN`/`Inf` deliberately unhandled: a `NaN` counter
  # never reads as increasing, which reads as idle.
  defp number(raw) do
    case Integer.parse(raw) do
      {value, ""} ->
        {:ok, value}

      _not_an_integer ->
        case Float.parse(raw) do
          {value, ""} -> {:ok, value}
          _not_a_number -> :error
        end
    end
  end

  @doc "The metric name this reads. A Caddy that renames it is a config change."
  @spec metric() :: String.t()
  def metric, do: config(:metric, @metric)

  @doc "The label per-host metrics attach. See `metric/0`."
  @spec host_label() :: String.t()
  def host_label, do: config(:host_label, @host_label)

  defp config(key, default) do
    :lagrange_hosting
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(key, default)
  end
end
