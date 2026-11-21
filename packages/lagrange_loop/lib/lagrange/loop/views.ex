defmodule Lagrange.Loop.Views do
  @moduledoc """
  The decision log and the merge queue files as views of the ledger
  (`coding-loop/FR-230`): a pure render behind a header that names the
  command and the hash of the body, and a check that reports a hand edit
  and changes nothing.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Decision

  @files %{"decisions" => "decisions.tsv", "queue" => "merge-queue.md"}
  @columns ~w(date person repo actor what why evidence undo reversed-by)

  @doc "The view names, `decisions` and `queue`."
  @spec names() :: [String.t()]
  def names, do: Map.keys(@files) |> Enum.sort()

  @doc "The default directory of the view files."
  @spec dir() :: Path.t()
  def dir, do: Path.join([System.user_home!(), ".claude", "orchestrator"])

  @doc "The default path of the view `name` under `dir`."
  @spec path(String.t(), Path.t()) :: Path.t()
  def path(name, dir \\ dir()), do: Path.join(dir, Map.fetch!(@files, name))

  @doc """
  `entries` narrowed to the repository named `opts[:repo]` and the actor
  `opts[:actor]` (`coding-loop/FR-707`), each when given.
  """
  @spec select([struct()], keyword()) :: [struct()]
  def select(entries, opts) do
    Enum.filter(entries, fn entry ->
      opts[:repo] in [nil, repo(entry)] and opts[:actor] in [nil, (entry.data || %{})["actor"]]
    end)
  end

  defp repo(entry), do: (entry.data || %{})["repo"] || Path.basename(entry.repo_root)

  @doc "The view `name` of `entries`, header first."
  @spec render(String.t(), [struct()]) :: String.t()
  def render(name, entries) do
    body = body(name, entries)
    header(name, hash(body)) <> "\n" <> body
  end

  @doc """
  The check of the view file `name` at `path` against a fresh render of
  `entries`: `ok`, `missing`, `stale` (an untouched file the ledger has
  moved past) or `drifted` with the first line that differs from the render.
  """
  @spec check(String.t(), Path.t(), [struct()]) :: String.t()
  def check(name, path, entries) do
    fresh = render(name, entries)

    case File.read(path) do
      {:error, _} ->
        "missing #{path}"

      {:ok, ^fresh} ->
        "ok #{path}"

      {:ok, text} ->
        [head | rest] = String.split(text, "\n", parts: 2) ++ [""]
        body = List.first(rest)

        if head == header(name, hash(body)),
          do: "stale #{path}: render it with mix lagrange.loop view #{name}",
          else: "drifted #{path}: " <> first_difference(text, fresh)
    end
  end

  defp first_difference(text, fresh) do
    file = String.split(text, "\n")
    render = String.split(fresh, "\n")
    length = max(length(file), length(render))

    {mine, theirs, n} =
      Enum.zip_with(
        [pad(file, length), pad(render, length), Enum.to_list(1..length)],
        &List.to_tuple/1
      )
      |> Enum.find(fn {a, b, _} -> a != b end)

    "line #{n} reads #{inspect(mine)}, the store renders #{inspect(theirs)}"
  end

  defp pad(lines, length), do: lines ++ List.duplicate("", length - length(lines))

  defp header(name, hash),
    do:
      "# rendered from the loop store by mix lagrange.loop view #{name}; body #{hash}; edits are not read back"

  defp hash(body),
    do: :crypto.hash(:sha256, body) |> Base.encode16(case: :lower) |> binary_part(0, 12)

  defp body("decisions", entries) do
    decisions = Enum.filter(entries, &(&1.kind == "decision"))
    reversed = Decision.reversed_by(decisions)

    rows =
      for entry <- decisions do
        data = entry.data || %{}

        [
          Date.to_iso8601(DateTime.to_date(entry.inserted_at)),
          entry.person,
          repo(entry),
          data["actor"],
          data["what"] || entry.text,
          data["why"],
          Enum.join(List.wrap(data["evidence"]), ", "),
          data["undo"],
          reversed[entry.key]
        ]
      end

    Enum.map_join([@columns | rows], "", &(Enum.map_join(&1, "\t", fn v -> cell(v) end) <> "\n"))
  end

  defp body("queue", entries) do
    for(
      %{kind: "merge"} = e <- entries,
      do: "- #{e.key} (#{e.state || "open"}): #{cell(e.text)}\n"
    )
    |> Enum.join()
  end

  defp cell(nil), do: ""
  defp cell(value), do: value |> to_string() |> String.replace(~r/[\t\r\n]+/, " ")
end
