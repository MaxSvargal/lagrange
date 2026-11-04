defmodule LagrangeSite.Links do
  @moduledoc """
  The pages a brief links to, read once by the platform into the workspace.

  Every link is fetched whatever its tag: its text is content the designer
  reads like any other. Each URL is fetched once, through
  `LagrangeSite.Fetch.get/2`, and turned into readable text by
  `LagrangeSite.Digest.text/1`.

  Pages are written to `source/<host>-<path-slug>.md`, at most 80
  characters; a name already taken in this call gets a short hash of its
  URL appended, so nothing is overwritten.

  A page that could not be fetched, or was not text, becomes an entry with
  a `:reason` and no file -- the designer is told which link it does not
  have, and the run goes on.
  """
  @moduledoc tier: :public

  require Logger

  alias LagrangeSite.Digest
  alias LagrangeSite.Fetch

  @max_name 80
  @timeout_ms 15_000
  @max_concurrency 8

  @type link :: %{required(:url) => String.t(), optional(:kind) => atom() | String.t()}

  @type entry ::
          %{
            url: String.t(),
            kind: atom() | String.t() | nil,
            path: String.t(),
            file: String.t() | nil,
            text: String.t() | nil,
            title: String.t() | nil,
            bytes: non_neg_integer()
          }
          | %{url: String.t(), kind: atom() | String.t() | nil, reason: term()}

  @doc """
  Fetches every link once and answers one entry per distinct URL, in the
  order given.

  `links` are maps with `:url` and `:kind` (atom or string keys), or bare URL
  strings. Options:

    * `:into` -- a directory; each page is written to `into/source/<name>.md`
      and its entry carries `:file` (absolute) and `:path` (`source/<name>.md`,
      relative to `into`). Without it nothing is written and the entry
      carries `:text`.
    * `:supervisor` -- the `Task.Supervisor` the fetches run under; required.
    * everything else is the network seam, passed to `Fetch.get/2` unchanged.
  """
  @spec fetch_all([link() | String.t()], keyword()) :: {:ok, [entry()]}
  def fetch_all(links, opts \\ []) when is_list(links) do
    {supervisor, opts} = Keyword.pop!(opts, :supervisor)
    {into, net} = Keyword.pop(opts, :into)

    fetched =
      links
      |> Enum.flat_map(&normalise/1)
      |> Enum.uniq_by(& &1.url)
      |> fetch(supervisor, net)

    {entries, _taken} = Enum.map_reduce(fetched, MapSet.new(), &write(&1, &2, into))
    {:ok, entries}
  end

  @doc """
  The file name a page is written under: `<host>-<path-slug>.md`, at most
  #{@max_name} characters. `taken` is the names already used; a collision
  gets a short hash of the URL.
  """
  @spec file_name(String.t(), MapSet.t()) :: String.t()
  def file_name(url, taken \\ MapSet.new()) do
    uri = URI.parse(url)
    host = (uri.host || "page") |> String.replace_prefix("www.", "") |> hyphenate()
    base = Enum.join(Enum.reject([host, hyphenate(uri.path || "")], &(&1 == "")), "-")
    name = fit(base, "") <> ".md"

    if MapSet.member?(taken, name),
      do: fit(base, "-" <> hash(url)) <> ".md",
      else: name
  end

  # --- fetching ----------------------------------------------------------------

  defp normalise(url) when is_binary(url), do: normalise(%{url: url})

  defp normalise(link) when is_map(link) do
    case field(link, :url) do
      "http" <> _ = url -> [%{url: url, kind: field(link, :kind)}]
      _ -> []
    end
  end

  defp normalise(_link), do: []

  defp field(link, key), do: Map.get(link, key) || Map.get(link, to_string(key))

  defp fetch([], _supervisor, _net), do: []

  defp fetch(links, supervisor, net) do
    supervisor
    |> Task.Supervisor.async_stream_nolink(links, &read(&1.url, net),
      max_concurrency: @max_concurrency,
      ordered: true,
      timeout: @timeout_ms,
      on_timeout: :kill_task
    )
    |> Enum.zip_with(links, fn
      {:ok, result}, link -> {link, result}
      {:exit, :timeout}, link -> {link, {:error, :timeout}}
      {:exit, reason}, link -> {link, {:error, {:crashed, reason}}}
    end)
  end

  defp read(url, net) do
    with {:ok, response} <- Fetch.get(url, net),
         :ok <- served(response),
         :ok <- text(response.body) do
      {:ok, readable(response)}
    end
  end

  defp served(%{status: status}) when status in 200..299, do: :ok
  defp served(%{status: status}), do: {:error, {:status, status}}

  defp text(body) when is_binary(body) do
    if String.valid?(body), do: :ok, else: {:error, :not_text}
  end

  defp readable(%{body: body} = response) do
    if html?(response) do
      text = Digest.text(body)
      {text, title(text)}
    else
      {String.trim(body), nil}
    end
  end

  defp html?(%{headers: headers, body: body}) do
    type = headers |> Map.get("content-type", "") |> List.wrap() |> Enum.join(" ")
    String.contains?(type, "html") or body |> String.trim_leading() |> String.starts_with?("<")
  end

  defp title("# " <> rest), do: rest |> String.split("\n", parts: 2) |> hd()
  defp title(_text), do: nil

  # --- writing -----------------------------------------------------------------

  defp write({link, {:ok, {text, title}}}, taken, into) do
    name = file_name(link.url, taken)
    path = Path.join("source", name)
    body = text <> "\n"

    entry = %{
      url: link.url,
      kind: link.kind,
      path: path,
      title: title,
      bytes: byte_size(body)
    }

    case store(into, path, body) do
      {:ok, file} ->
        {Map.merge(entry, %{file: file, text: if(into, do: nil, else: body)}),
         MapSet.put(taken, name)}

      {:error, reason} ->
        {failed(link, {:write_failed, reason}), taken}
    end
  end

  defp write({link, {:error, reason}}, taken, _into), do: {failed(link, reason), taken}

  defp failed(link, reason) do
    Logger.info("brief link #{link.url} not read: #{inspect(reason)}")
    %{url: link.url, kind: link.kind, reason: reason}
  end

  defp store(nil, _path, _body), do: {:ok, nil}

  defp store(into, path, body) do
    file = Path.join(Path.expand(into), path)

    with :ok <- File.mkdir_p(Path.dirname(file)),
         :ok <- File.write(file, body) do
      {:ok, file}
    end
  end

  # --- names -------------------------------------------------------------------

  # The base cut so that base <> suffix <> ".md" is at most @max_name.
  defp fit(base, suffix) do
    room = @max_name - String.length(".md") - String.length(suffix)
    (base |> String.slice(0, room) |> String.trim_trailing("-")) <> suffix
  end

  defp hash(url),
    do: :sha256 |> :crypto.hash(url) |> Base.encode16(case: :lower) |> binary_part(0, 6)

  defp hyphenate(text) do
    text
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end
end
