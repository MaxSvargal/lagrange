defmodule LagrangeHost.Published do
  @moduledoc """
  Requests the product's published hostnames over HTTPS, a batch at a time, waiting
  through the platform's starting page, and turns each answer into a report item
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

  @doc "Up to `count` of `hostnames`, chosen at random, or all of them."
  @spec sample([String.t()], :all | pos_integer()) :: [String.t()]
  def sample(hostnames, :all), do: hostnames
  def sample(hostnames, count), do: hostnames |> Enum.take_random(count) |> Enum.sort()

  @doc """
  Each hostname's final answer, in order. Options: `:batch` (3) hostnames requested at
  once, `:wait` (120) seconds a hostname may stay starting or answer 5xx, `:before_batch`
  called with each batch first, `:request` replacing the HTTPS GET and `:sleep`
  replacing `Process.sleep/1`.
  """
  @spec probe([String.t()], keyword()) :: [{String.t(), answer()}]
  def probe(hostnames, opts \\ []) do
    batch = Keyword.get(opts, :batch, @batch)
    before = Keyword.get(opts, :before_batch, fn _batch -> :ok end)

    hostnames
    |> Enum.chunk_every(batch)
    |> Enum.flat_map(fn hosts ->
      before.(hosts)

      hosts
      |> Task.async_stream(&{&1, answer(&1, deadline(opts), opts)},
        max_concurrency: batch,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, result} -> result end)
    end)
  end

  defp deadline(opts),
    do: System.monotonic_time(:millisecond) + Keyword.get(opts, :wait, @wait_seconds) * 1_000

  defp answer(host, deadline, opts) do
    request = Keyword.get(opts, :request, &get/1)
    sleep = Keyword.get(opts, :sleep, &Process.sleep/1)

    case classify(request.("https://#{host}/")) do
      {retry, answer} when is_integer(retry) ->
        if System.monotonic_time(:millisecond) + retry < deadline do
          sleep.(retry)
          answer(host, deadline, opts)
        else
          answer
        end

      answer ->
        answer
    end
  end

  defp classify({:ok, %{status: status}}) when status < 500, do: {:ok, status}

  defp classify({:ok, %{status: 503} = response}) do
    cond do
      response.body =~ "<title>Not published yet</title>" ->
        {:not_published, 503}

      response.body =~ "<title>Unavailable</title>" ->
        {:unavailable, 503}

      retry = retry_after(response) ->
        {retry, {:starting, 503}}

      true ->
        {@retry_ms, {:failed, 503}}
    end
  end

  defp classify({:ok, %{status: status}}), do: {@retry_ms, {:failed, status}}
  defp classify({:error, reason}), do: {@retry_ms, {:failed, reason}}

  defp retry_after(%{headers: headers}) do
    with [value | _] <- Map.get(headers, "retry-after"),
         {seconds, ""} <- Integer.parse(value) do
      max(seconds, 1) * 1_000
    else
      _none -> nil
    end
  end

  @doc false
  @spec get(String.t()) :: {:ok, response()} | {:error, String.t()}
  def get(url) do
    case Req.get(url, retry: false, redirect: false, receive_timeout: 15_000) do
      {:ok, response} ->
        {:ok, %{status: response.status, headers: response.headers, body: body(response.body)}}

      {:error, exception} ->
        {:error, Exception.message(exception)}
    end
  end

  defp body(body) when is_binary(body), do: body
  defp body(_decoded), do: ""

  @doc "One item per hostname, named `published:HOST`; a failing one's next step is `next`."
  @spec items([{String.t(), answer()}], String.t()) :: [Report.item()]
  def items(answers, next) do
    for {host, answer} <- answers do
      {status, detail} = verdict(answer)
      Report.item(status, "published:#{host}", detail, if(status == "fail", do: next))
    end
  end

  @doc """
  What a deploy reports: an item for each hostname that did not answer, and one summary.
  `nil` hostnames means the release runs no hosting extension.
  """
  @spec deploy_items([String.t()] | nil, [{String.t(), answer()}], String.t()) :: [
          Report.item()
        ]
  def deploy_items(nil, _answers, _next), do: []

  def deploy_items(published, answers, next) do
    flagged = answers |> items(next) |> Enum.reject(&(&1.status == "ok"))
    answered = Enum.count(answers, &match?({_, {:ok, _}}, &1))
    pending = Enum.count(answers, &match?({_, {:not_published, _}}, &1))

    summary =
      Report.item(
        "ok",
        "published",
        "#{answered} of #{length(answers)} requested answered, #{pending} not published yet; " <>
          "#{length(published)} published"
      )

    flagged ++ [summary]
  end

  defp verdict({:ok, status}), do: {"ok", "answered #{status}"}
  defp verdict({:not_published, _}), do: {"ok", "not published yet"}

  defp verdict({:starting, _}),
    do: {"warn", "still starting after the wait; the start's hold reports it if it stays"}

  defp verdict({:unavailable, _}), do: {"fail", "answered the fault page: its sandbox failed"}
  defp verdict({:failed, status}) when is_integer(status), do: {"fail", "answered #{status}"}
  defp verdict({:failed, reason}), do: {"fail", "no answer: #{reason}"}
end
