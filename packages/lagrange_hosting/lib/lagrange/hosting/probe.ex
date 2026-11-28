defmodule Lagrange.Hosting.Probe do
  @moduledoc """
  The questions the platform asks of a hosted application in its sandbox:
  does it compile, does every route answer (`sandbox/FR-001`), its path
  percent-encoded (`sandbox/FR-319`), and does it serve the stylesheets and
  scripts its page links (`platform/FR-106`).

  A generation gate and a publish smoke gate both ask them, and must get the
  same answer; the gate that decides "generation is finished" is
  the product port's `completion/2`.
  """
  @moduledoc tier: :public

  alias Lagrange.Poll

  @type failure ::
          {:compile, String.t()}
          | {:route, String.t()}
          | {:unreachable, String.t()}

  # A cold compile of a generated Phoenix application with Ash in it.
  @compile_timeout 900_000

  # How long a route is given to answer after the server was launched.
  # `MaterializedApp.restart/1` returns when `mix phx.server` is running, not
  # when it is listening, and the first request also pays for the runtime
  # compile of every template.
  @route_deadline 180_000
  @build_ceiling 600_000
  @request_timeout 15_000
  @last_request 1_000
  @route_concurrency 16
  @max_hops 10
  @page_bytes 2_000_000

  @doc """
  Does the application in this sandbox compile?

  Public because a publish asks the same question of the same sandbox and must
  get the same answer. A second compile step
  written beside this one would be two definitions of "it builds" — and the one
  that drifts is always the one nobody was reading when the compiler changed.
  """
  @spec compiles(struct(), keyword()) :: :ok | {:error, failure()}
  def compiles(record, opts) do
    script_opts = [
      timeout: Keyword.get(opts, :compile_timeout, @compile_timeout),
      dir: Keyword.get(opts, :dir, "/workspace")
    ]

    case Lagrange.Hosting.Script.run(record, "mix compile", script_opts) do
      {:ok, %{status: 0}} ->
        :ok

      {:ok, %{status: status, tail: tail}} ->
        {:error,
         {:compile, "the generated application does not compile (exit #{status}):\n" <> tail}}

      {:error, reason} ->
        {:error,
         {:compile, "the generated application could not be compiled: #{inspect(reason)}"}}
    end
  end

  # ⚠️ Every page, not the first one. A split that bound one page and left the
  # rest carrying a stale reference produces exactly one working route, and a
  # gate that asked only about `/` would report that application as finished.
  @doc """
  Does every route answer `200` at this address?

  Public for the same reason as `compiles/2`: this is the platform's one
  definition of "serving", and the publish smoke gate is that question asked
  after a deployment rather than after a generation. Two gates that disagree
  about what serving means is the drift this one was written to prevent.

  `:accept` is the status predicate, `200` only by default. The proof after an
  agent turn passes "not a 5xx", because a redirect an agent wrote
  may be intended where one in a generated page is a defect.

  Only `address` is ever asked (`agents/FR-377`). A redirect on that address is
  followed within a bound of hops; a redirect to any other address is an
  answer, not followed, and the route counts as served.

  `:building`, a function answering whether the server is still compiling,
  extends `:deadline` while it answers `true`, up to `:build_ceiling` in all
  (`agents/FR-491`).
  """
  @spec serves(String.t() | nil, [String.t()], keyword()) :: :ok | {:error, failure()}
  def serves(address, routes, opts) when is_binary(address) do
    now = System.monotonic_time(:millisecond)

    wait = %{
      deadline: Keyword.get(opts, :deadline, @route_deadline),
      ceiling: now + Keyword.get(opts, :build_ceiling, @build_ceiling),
      building?: Keyword.get(opts, :building, fn -> false end),
      accept: Keyword.get(opts, :accept, &(&1 == 200))
    }

    ask(address, routes, wait)
  end

  def serves(_no_address, _routes, _opts) do
    {:error, {:unreachable, "the sandbox reports no address, so no route could be asked"}}
  end

  defp ask(address, routes, wait) do
    deadline = System.monotonic_time(:millisecond) + wait.deadline

    routes
    |> Task.async_stream(&answered(address, &1, deadline, wait.accept),
      max_concurrency: @route_concurrency,
      ordered: true,
      timeout: :infinity
    )
    |> Enum.find_value(:ok, fn
      {:ok, :ok} -> nil
      {:ok, refused} -> refused
    end)
    |> case do
      {:unanswered, refused} ->
        if System.monotonic_time(:millisecond) < wait.ceiling and wait.building?.(),
          do: ask(address, routes, wait),
          else: refused

      answer ->
        answer
    end
  end

  # The first request is retried, because a launched server is not yet a
  # listening one. A **status** is not retried: a route that answered `500`
  # answered, and asking again only delays naming it.
  defp answered(address, route, deadline, accept) do
    remaining_ms = max(deadline - System.monotonic_time(:millisecond), 0)

    fn ->
      case request(address, route, deadline, :none) do
        {:left, _status} ->
          {:halt, :ok}

        :looped ->
          {:halt, {:error, {:route, looped(route)}}}

        {:ok, status, _body} ->
          if accept.(status),
            do: {:halt, :ok},
            else: {:halt, {:error, {:route, "#{route} answered #{status}"}}}

        {:error, reason} ->
          {:cont, reason}
      end
    end
    |> Poll.until(timeout_ms: remaining_ms, every_ms: 500)
    |> case do
      {:timeout, reason} ->
        {:unanswered, {:error, {:route, "#{route} never answered: #{inspect(reason)}"}}}

      answer ->
        answer
    end
  end

  defp request(address, path, deadline, body),
    do: hop(url(address, path), URI.parse("http://#{address}"), deadline, body, 0)

  # A route's path as the router declares it may hold characters a request
  # target may not (`sandbox/FR-319`); an escape already in it is kept.
  defp url(address, path),
    do: "http://#{address}" <> URI.encode(path, &(&1 == ?% or URI.char_unescaped?(&1)))

  defp hop(_url, _origin, _deadline, _body, hops) when hops > @max_hops, do: :looped

  defp hop(url, origin, deadline, body, hops) do
    remaining_ms = max(deadline - System.monotonic_time(:millisecond), @last_request)
    timeout = min(@request_timeout, remaining_ms)

    case Req.get(url,
           receive_timeout: timeout,
           retry: false,
           redirect: false,
           # A 500 is an answer this gate has to see, not an exception to raise.
           decode_body: false,
           into: :self
         ) do
      {:ok, %Req.Response{status: status} = response} when status in 300..399 ->
        redirected(response, url, origin, deadline, body, hops)

      {:ok, %Req.Response{status: status} = response} ->
        with {:ok, read} <- read(response, body, timeout), do: {:ok, status, read}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp redirected(%Req.Response{status: status} = response, url, origin, deadline, body, hops) do
    Req.cancel_async_response(response)

    case Req.Response.get_header(response, "location") do
      [location | _] ->
        target = URI.merge(URI.parse(url), location)

        if same_address?(target, origin),
          do: hop(URI.to_string(target), origin, deadline, body, hops + 1),
          else: {:left, status}

      [] ->
        {:ok, status, ""}
    end
  end

  defp read(response, :none, _timeout) do
    Req.cancel_async_response(response)
    {:ok, ""}
  end

  defp read(response, :some, timeout), do: chunks(response, "", 1, timeout)
  defp read(response, {:max, bytes}, timeout), do: chunks(response, "", bytes, timeout)

  defp chunks(%Req.Response{body: %{ref: ref}} = response, acc, limit, timeout) do
    receive do
      {^ref, _} = message ->
        case Req.parse_message(response, message) do
          {:ok, parts} -> take(parts, response, acc, limit, timeout)
          {:error, reason} -> {:error, reason}
          :unknown -> chunks(response, acc, limit, timeout)
        end
    after
      timeout ->
        Req.cancel_async_response(response)
        {:error, :timeout}
    end
  end

  defp take([], response, acc, limit, timeout), do: chunks(response, acc, limit, timeout)
  defp take([:done | _], _response, acc, _limit, _timeout), do: {:ok, acc}

  defp take([{:trailers, _} | parts], response, acc, limit, timeout),
    do: take(parts, response, acc, limit, timeout)

  defp take([{:data, data} | parts], response, acc, limit, timeout) do
    acc = acc <> data

    if byte_size(acc) >= limit do
      Req.cancel_async_response(response)
      {:ok, acc}
    else
      take(parts, response, acc, limit, timeout)
    end
  end

  @doc """
  Does every stylesheet and script the page at `route` links from this
  address answer `200` with a body? A link to another host is not asked.
  """
  @spec links_served(String.t(), String.t()) :: :ok | {:error, failure()}
  def links_served(address, route) do
    deadline = System.monotonic_time(:millisecond) + @route_deadline

    case request(address, route, deadline, {:max, @page_bytes}) do
      {:ok, 200, page} ->
        page |> linked() |> Enum.find_value(:ok, &unserved(address, &1, deadline))

      {:left, _status} ->
        :ok

      {:ok, status, _body} ->
        {:error, {:route, "#{route} answered #{status}"}}

      :looped ->
        {:error, {:route, looped(route)}}

      {:error, reason} ->
        {:error, {:route, "#{route} never answered: #{inspect(reason)}"}}
    end
  end

  defp linked(page) do
    stylesheets =
      for [tag] <- Regex.scan(~r/<link\b[^>]*>/i, page),
          tag =~ ~r/\brel=["']?stylesheet\b/i,
          [_, href] <- [Regex.run(~r/\bhref=["']([^"']+)["']/i, tag)],
          do: href

    scripts = for [_, src] <- Regex.scan(~r/<script\b[^>]*\bsrc=["']([^"']+)["']/i, page), do: src

    (stylesheets ++ scripts)
    |> Enum.filter(&String.match?(&1, ~r{^/(?!/)}))
    |> Enum.uniq()
  end

  defp unserved(address, path, deadline) do
    case request(address, path, deadline, :some) do
      {:ok, 200, body} when byte_size(body) > 0 ->
        nil

      {:left, _status} ->
        nil

      {:ok, 200, _empty} ->
        {:error, {:route, "#{path}, which the page links, is empty"}}

      {:ok, status, _body} ->
        {:error, {:route, "#{path}, which the page links, answered #{status}"}}

      :looped ->
        {:error, {:route, looped(path)}}

      {:error, reason} ->
        {:error, {:route, "#{path} never answered: #{inspect(reason)}"}}
    end
  end

  defp looped(path), do: "#{path} redirected more than #{@max_hops} times"

  defp same_address?(%URI{scheme: "http", host: host, port: port}, %URI{host: host, port: port}),
    do: true

  defp same_address?(_target, _origin), do: false
end
