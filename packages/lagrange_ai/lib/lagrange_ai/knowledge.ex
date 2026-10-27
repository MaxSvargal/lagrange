defmodule LagrangeAi.Knowledge do
  @moduledoc """
  The chat's answers from the owner's documents (`design/FR-376`): each
  document is split into passages kept with a full-text index, a question
  finds the passages that share its words, and the chat turn is handed them
  with their documents' names and asked to name the one it used.
  """

  alias LagrangeAi.Chat

  @table "knowledge_passages"
  @passage_chars 1200
  @limit 4

  @rule """
  Documents the owner added follow, each in a <document> tag with its name. \
  When one of them holds the answer, answer from it and name it, as \
  (Source: <name>). When none of them holds the answer, answer as the \
  instructions above say, and never present anything as coming from a \
  document.\
  """

  @type passage :: %{document: String.t(), body: String.t()}

  @doc "The statements that create the passages table and its full-text index."
  @spec migration() :: [String.t()]
  def migration do
    [
      """
      CREATE TABLE IF NOT EXISTS #{@table} (
        id bigserial PRIMARY KEY,
        document text NOT NULL,
        position integer NOT NULL,
        body text NOT NULL,
        search tsvector GENERATED ALWAYS AS (to_tsvector('simple', document || ' ' || body)) STORED,
        inserted_at timestamp NOT NULL DEFAULT now()
      )
      """,
      "CREATE INDEX IF NOT EXISTS #{@table}_search_index ON #{@table} USING gin (search)",
      "CREATE INDEX IF NOT EXISTS #{@table}_document_index ON #{@table} (document)"
    ]
  end

  @doc "`text` as passages of about #{@passage_chars} characters, split between paragraphs."
  @spec passages(String.t()) :: [String.t()]
  def passages(text) do
    text
    |> String.split(~r/\n\s*\n/u, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.flat_map(&pieces/1)
    |> Enum.chunk_while(
      "",
      fn paragraph, passage ->
        cond do
          passage == "" ->
            {:cont, paragraph}

          String.length(passage) + String.length(paragraph) < @passage_chars ->
            {:cont, passage <> "\n\n" <> paragraph}

          true ->
            {:cont, passage, paragraph}
        end
      end,
      fn
        "" -> {:cont, ""}
        passage -> {:cont, passage, ""}
      end
    )
  end

  defp pieces(paragraph) do
    if String.length(paragraph) <= @passage_chars,
      do: [paragraph],
      else:
        paragraph
        |> String.graphemes()
        |> Enum.chunk_every(@passage_chars)
        |> Enum.map(&Enum.join/1)
  end

  @doc "Keeps `text` as the document `name`, in place of any document of that name."
  @spec add(module(), String.t(), String.t()) :: :ok
  def add(repo, name, text) do
    repo.transaction(fn ->
      remove(repo, name)

      text
      |> passages()
      |> Enum.with_index()
      |> Enum.each(fn {body, position} ->
        repo.query!("INSERT INTO #{@table} (document, position, body) VALUES ($1, $2, $3)", [
          name,
          position,
          body
        ])
      end)
    end)

    :ok
  end

  @doc "Forgets the document `name`; the chat no longer answers from it."
  @spec remove(module(), String.t()) :: :ok
  def remove(repo, name) do
    repo.query!("DELETE FROM #{@table} WHERE document = $1", [name])
    :ok
  end

  @doc "The documents kept, by name."
  @spec documents(module()) :: [String.t()]
  def documents(repo) do
    %{rows: rows} = repo.query!("SELECT DISTINCT document FROM #{@table} ORDER BY document", [])
    Enum.map(rows, &hd/1)
  end

  @doc "The passages sharing most words with `question`, best first."
  @spec search(module(), String.t(), pos_integer()) :: [passage()]
  def search(repo, question, limit \\ @limit) do
    case terms(question) do
      "" ->
        []

      terms ->
        %{rows: rows} =
          repo.query!(
            """
            SELECT document, body FROM #{@table}
            WHERE search @@ to_tsquery('simple', $1)
            ORDER BY ts_rank(search, to_tsquery('simple', $1)) DESC, document, position
            LIMIT $2
            """,
            [terms, limit]
          )

        Enum.map(rows, fn [document, body] -> %{document: document, body: body} end)
    end
  end

  defp terms(question) do
    question
    |> String.downcase()
    |> String.split(~r/[^\p{L}\p{N}]+/u, trim: true)
    |> Enum.filter(&(String.length(&1) > 2))
    |> Enum.uniq()
    |> Enum.map_join(" | ", &(&1 <> ":*"))
  end

  @doc """
  Answers `messages` as `LagrangeAi.Chat.turn/2` does, from the passages
  `:search` (`fn question -> [passage()] end`) or `:repo` finds for the last
  question, after the owner's `:system` instructions. The reply's `sources`
  are the documents it names.
  """
  @spec turn([map()], keyword()) ::
          {:ok, %{text: String.t(), proposals: [map()], sources: [String.t()]}}
          | {:error, LagrangeAi.Gateway.failure()}
  def turn(messages, opts) do
    found = found(question(messages), opts)
    system = system(Keyword.get(opts, :system), found)

    with {:ok, reply} <- Chat.turn(messages, Keyword.put(opts, :system, system)) do
      names = found |> Enum.map(& &1.document) |> Enum.uniq()
      {:ok, Map.put(reply, :sources, Enum.filter(names, &String.contains?(reply.text, &1)))}
    end
  end

  defp found(question, opts) do
    cond do
      search = opts[:search] -> search.(question)
      repo = opts[:repo] -> search(repo, question)
      true -> []
    end
  end

  defp question(messages) do
    Enum.find_value(Enum.reverse(messages), "", fn
      %{"role" => "user", "content" => content} when is_binary(content) -> content
      _other -> nil
    end)
  end

  @doc "The system prompt: the owner's `instructions`, then the `passages` with their documents' names."
  @spec system(String.t() | nil, [passage()]) :: String.t() | nil
  def system(instructions, []), do: instructions

  def system(instructions, passages) do
    documents =
      passages
      |> Enum.group_by(& &1.document, & &1.body)
      |> Enum.map_join("\n", fn {name, bodies} ->
        ~s(<document name="#{escape(name)}">\n#{Enum.join(bodies, "\n\n")}\n</document>)
      end)

    Enum.join(Enum.reject([instructions, @rule, documents], &(&1 in [nil, ""])), "\n\n")
  end

  defp escape(name), do: String.replace(name, ~s("), "&quot;")
end
