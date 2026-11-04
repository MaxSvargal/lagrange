defmodule LagrangeSite.Discovery do
  @moduledoc """
  Finding a page worth learning from, searched on the product category and
  nothing else.

  `search/2` takes a category string, not the brief, and cannot reach one: a
  search on the customer's own business name would return the customer's own
  site, capture it, and derive the design from the thing being replaced, a
  failure that looks like success. The caller stores the category it
  searched on, so a run that searched for a brand stays visible in the data
  afterward.

  One provider, one phrasing (`query/1`), fifteen results. Each candidate
  keeps Exa's `image` field as a thumbnail fallback.

  With no `:api_key`, `search/2` refuses by its own name rather than sending
  a request that comes back `401` and reads as "found nothing".

  Requests go out through `LagrangeSite.Fetch.post/3`, like every
  other socket this feature opens.
  """
  @moduledoc tier: :public

  alias LagrangeSite.Fetch

  # Fifteen: enough that ten survive a capture check on an ordinary
  # category, in one parallel round of captures.
  @results 15
  @base_url "https://api.exa.ai"

  @type candidate :: %{url: String.t(), title: String.t() | nil, image: String.t() | nil}

  @type refusal ::
          Fetch.refusal()
          | %{kind: :search_unconfigured}
          | %{kind: :search_unreadable, status: pos_integer()}
          | %{kind: :no_candidates, category: String.t()}

  @doc """
  Searches for reference candidates for one product category.

  Options: `:api_key` and `:base_url` (default `#{@base_url}`), and
  everything else is passed to `LagrangeSite.Fetch.post/3` -- so a
  test supplies a resolver and a transport and asserts on the request that was
  built.
  """
  @spec search(String.t(), keyword()) :: {:ok, [candidate()]} | {:error, refusal()}
  def search(category, opts \\ []) when is_binary(category) do
    with {:ok, key} <- api_key(opts),
         {:ok, response} <- post(query(category), key, opts) do
      candidates(response, category)
    end
  end

  @doc """
  The first candidate, or a refusal naming the category that found none.

  Separate from `search/2` so the choice is a value a caller can inspect rather
  than a side effect of searching.
  """
  @spec choose([candidate()], String.t()) :: {:ok, candidate()} | {:error, refusal()}
  def choose([candidate | _rest], _category), do: {:ok, candidate}
  def choose([], category), do: {:error, %{kind: :no_candidates, category: category}}

  @doc """
  The query string one category produces, exported so a test reads it rather
  than restating the format.
  """
  @spec query(String.t()) :: String.t()
  def query(category), do: "#{String.trim(category)} website"

  defp api_key(opts) do
    case Keyword.get(opts, :api_key) do
      key when is_binary(key) and key != "" -> {:ok, key}
      _absent -> {:error, %{kind: :search_unconfigured}}
    end
  end

  defp post(query, key, opts) do
    url = Keyword.get(opts, :base_url, @base_url) <> "/search"

    # `query/1` and nothing else: no brief is in scope here.
    body = %{"query" => query, "numResults" => @results, "type" => "auto"}

    Fetch.post(url, body, Keyword.put(opts, :headers, [{"x-api-key", key}]))
  end

  defp candidates(%{status: status}, _category) when status < 200 or status >= 300 do
    {:error, %{kind: :search_unreadable, status: status}}
  end

  defp candidates(%{body: body}, category) do
    case decode_object(body) do
      {:ok, %{"results" => results}} when is_list(results) ->
        results |> Enum.flat_map(&candidate/1) |> chosen(category)

      # A body that is not the shape agreed on is not "no results". Reporting
      # it as one would hide that the search itself broke.
      _other ->
        {:error, %{kind: :search_unreadable, status: 200}}
    end
  end

  defp chosen([], category), do: {:error, %{kind: :no_candidates, category: category}}
  defp chosen(candidates, _category), do: {:ok, candidates}

  defp candidate(%{"url" => url} = result) when is_binary(url) and url != "" do
    [%{url: url, title: result["title"], image: image(result["image"])}]
  end

  defp candidate(_result), do: []

  defp image("http" <> _rest = url), do: url
  defp image(_absent), do: nil

  defp decode_object(body) when is_map(body), do: {:ok, body}

  defp decode_object(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, decoded} when is_map(decoded) -> {:ok, decoded}
      _undecodable -> :error
    end
  end

  defp decode_object(_body), do: :error
end
