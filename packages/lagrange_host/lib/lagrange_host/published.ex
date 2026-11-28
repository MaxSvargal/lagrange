defmodule LagrangeHost.Published do
  @moduledoc """
  Requests the product's published hostnames over HTTPS, a few at a time, waiting through
  the platform's starting page, and turns the answers into report items
  (`deployment/FR-311`, `deployment/FR-314`).
  """
  @moduledoc tier: :internal

  alias LagrangeHost.Report

  @type answer ::
          {:ok, pos_integer()}
          | {:not_published, pos_integer()}
          | {:starting, pos_integer()}
          | {:unavailable, pos_integer()}
          | {:failed, pos_integer() | String.t()}
  @type response :: %{status: pos_integer(), headers: map(), body: String.t()}

  @batch 3
  @wait_seconds 120
  @retry_ms 5_000
  @request_ms 15_000
  @hops 3

  @doc false
  @spec pages() :: %{starting: String.t(), not_published: String.t(), unavailable: String.t()}
  def pages,
    do: %{
      starting: "<title>Starting…</title>",
      not_published: "<title>Not published yet</title>",
      unavailable: "<title>Unavailable</title>"
    }

  @doc """
  The items for `hostnames`, `nil` when the release runs no hosting extension: one
  `published:HOST` item for each host that did not answer 2xx (each host with `each: true`)
  and one summary; a failing item's next step is `next`.

  Options: `:sample` (`:all`) hosts requested, chosen at random; `:batch` (3) requests at
  once; `:wait` (120) seconds a host may stay starting, answer another 5xx or not answer;
  `:before_batch` called with each `batch` of hosts before any of them is requested;
  `:request` replacing the HTTPS GET; `:sleep` replacing `Process.sleep/1`; `:now` replacing
  the monotonic clock, in milliseconds. A request that raises counts as no answer. A 3xx whose `Location` is on the same host is
  followed at most 3 times; a redirect that never ends is no answer and is retried, and a
  redirect to another host fails.
  """
  @spec report([String.t()] | nil, String.t(), keyword()) :: [Report.item()]
  def report(nil, _next, _opts), do: []

  def report(hostnames, next, opts) do
    answers = hostnames |> sample(Keyword.get(opts, :sample, :all)) |> probe(opts)
    shown = if opts[:each], do: answers, else: Enum.reject(answers, &match?({_, {:ok, _}}, &1))

    items =
      for {host, answer} <- shown do
        {status, detail} = verdict(answer)
        Report.item(status, "published:#{host}", detail, if(status == "fail", do: next))
      end

    answered = Enum.count(answers, &match?({_, {:ok, _}}, &1))

    summary =
      Report.item(
        "ok",
        "published",
        "#{answered} of #{length(answers)} requested answered 2xx; #{length(hostnames)} published"
      )

    items ++ [summary]
  end

  defp sample(hostnames, :all), do: hostnames
  defp sample(hostnames, count), do: hostnames |> Enum.take_random(count) |> Enum.sort()

  defp probe(hostnames, opts) do
    batch = Keyword.get(opts, :batch, @batch)
    before = Keyword.get(opts, :before_batch, fn _batch -> :ok end)

    hostnames
    |> Stream.chunk_every(batch)
    |> Stream.flat_map(fn hosts ->
      before.(hosts)
      hosts
    end)
    |> Task.async_stream(&{&1, answer(&1, deadline(opts), opts)},
      max_concurrency: batch,
      timeout: :infinity
    )
    |> Enum.map(fn {:ok, result} -> result end)
  end

  defp deadline(opts),
    do: now(opts) + Keyword.get(opts, :wait, @wait_seconds) * 1_000

  defp now(opts), do: Keyword.get(opts, :now, fn -> System.monotonic_time(:millisecond) end).()

  defp answer(host, deadline, opts) do
    timeout = max(min(@request_ms, deadline - now(opts)), 1_000)
    request = Keyword.get(opts, :request, &get(&1, timeout))
    sleep = Keyword.get(opts, :sleep, &Process.sleep/1)

    case classify(fetch(request, host, "https://#{host}/", @hops)) do
      {retry, answer} when is_integer(retry) ->
        if now(opts) + retry < deadline do
          sleep.(retry)
          answer(host, deadline, opts)
        else
          answer
        end

      answer ->
        answer
    end
  end

  defp fetch(request, host, url, hops) do
    case request(request, url) do
      {:ok, %{status: status} = response} when status in 300..399 ->
        case same_host(response, url, host) do
          nil -> {:ok, response}
          _next when hops == 0 -> {:error, "redirected more than #{@hops} times on the same host"}
          next -> fetch(request, host, next, hops - 1)
        end

      other ->
        other
    end
  end

  defp same_host(%{headers: headers}, url, host) do
    with [location | _] <- Map.get(headers, "location"),
         %URI{scheme: scheme, host: ^host} = target when scheme in ["http", "https"] <-
           URI.merge(url, location) do
      URI.to_string(target)
    else
      _other -> nil
    end
  rescue
    URI.Error -> nil
  end

  defp request(request, url) do
    request.(url)
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp classify({:ok, %{status: status}}) when status in 200..299, do: {:ok, status}

  defp classify({:ok, %{status: 503} = response}) do
    pages = pages()

    cond do
      response.body =~ pages.not_published -> {:not_published, 503}
      response.body =~ pages.unavailable -> {:unavailable, 503}
      retry = retry_after(response) -> {retry, {:starting, 503}}
      response.body =~ pages.starting -> {@retry_ms, {:starting, 503}}
      true -> {@retry_ms, {:failed, 503}}
    end
  end

  defp classify({:ok, %{status: status}}) when status >= 500, do: {@retry_ms, {:failed, status}}
  defp classify({:ok, %{status: status}}), do: {:failed, status}
  defp classify({:error, reason}), do: {@retry_ms, {:failed, reason}}

  defp retry_after(%{headers: headers}) do
    with [value | _] <- Map.get(headers, "retry-after"),
         {seconds, ""} <- Integer.parse(value) do
      max(seconds, 1) * 1_000
    else
      _none -> nil
    end
  end

  defp get(url, timeout) do
    case Req.get(url, retry: false, redirect: false, receive_timeout: timeout) do
      {:ok, response} ->
        {:ok, %{status: response.status, headers: response.headers, body: body(response.body)}}

      {:error, exception} ->
        {:error, Exception.message(exception)}
    end
  end

  defp body(body) when is_binary(body), do: body
  defp body(_decoded), do: ""

  defp verdict({:ok, status}), do: {"ok", "answered #{status}"}

  defp verdict({:not_published, _}),
    do:
      {"warn",
       "answered the not-published page though its environment's latest deployment is live"}

  defp verdict({:starting, _}),
    do: {"warn", "still starting after the wait; the start's hold reports it if it stays"}

  defp verdict({:unavailable, _}), do: {"fail", "answered the fault page: its sandbox failed"}
  defp verdict({:failed, status}) when is_integer(status), do: {"fail", "answered #{status}"}
  defp verdict({:failed, reason}), do: {"fail", "no answer: #{reason}"}
end
