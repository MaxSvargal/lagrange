defmodule Gatehouse.MessageCheck do
  @moduledoc """
  No Cyrillic in the messages of the commits a landing carries
  (`verification/FR-1424`). `range/2` judges every commit of a git range,
  merges and fixups included, whatever the checkout's `text:` settings: commit
  messages are English in every product. It fails closed, a range git cannot
  read is an error, and a finding names the commit and the message line, never
  the text. `text/1` judges one message before it is committed, and also
  refuses an `Approved-By:` line, which only a person's task writes
  (`verification/FR-9140`).
  """
  @moduledoc tier: :public

  @type finding :: %{sha: String.t(), line: pos_integer()}

  @doc """
  `:ok`, or `{:error, [finding]}` for the commits of `range` (for example
  `origin/main..HEAD`) whose message holds Cyrillic, or `{:error, {:git, output}}`
  when git cannot list the range.
  """
  @spec range(Path.t(), String.t()) :: :ok | {:error, [finding()] | {:git, String.t()}}
  def range(dir, range) do
    case System.cmd("git", ["log", "-z", "--format=%H%n%B", range],
           cd: dir,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        found =
          out
          |> String.split("\0", trim: true)
          |> Enum.flat_map(fn record ->
            [sha | message] = String.split(record, "\n")

            for line <- cyrillic_lines(Enum.join(message, "\n")),
                do: %{sha: String.trim(sha), line: line}
          end)

        if found == [], do: :ok, else: {:error, found}

      {out, _} ->
        {:error, {:git, String.trim(out)}}
    end
  end

  @doc """
  `:ok`, or `{:error, findings}`: `%{line: n}` for each line of `message`
  that holds Cyrillic, and `%{line: n, rule: :approved_by_by_hand}` for each
  line that starts `Approved-By:`.
  """
  @spec text(String.t()) ::
          :ok | {:error, [%{required(:line) => pos_integer(), optional(:rule) => atom()}]}
  def text(message) do
    approvals =
      for {line, n} <- message |> String.split("\n") |> Enum.with_index(1),
          String.starts_with?(line, "Approved-By:"),
          do: %{line: n, rule: :approved_by_by_hand}

    case Enum.map(cyrillic_lines(message), &%{line: &1}) ++ approvals do
      [] -> :ok
      found -> {:error, found}
    end
  end

  @doc "One line per finding, naming the commit and the message line."
  @spec format([finding()] | {:git, String.t()}) :: String.t()
  def format({:git, out}),
    do: "could not read the commit range, so no message was judged: " <> out

  def format(findings) do
    Enum.map_join(findings, "\n", fn f ->
      "the message of #{f.sha} line #{f.line} holds Cyrillic; commit messages are English " <>
        "(reword the commit, keep its tree)"
    end)
  end

  defp cyrillic_lines(message) do
    message
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.filter(fn {line, _} -> Gatehouse.Text.cyrillic?(line) end)
    |> Enum.map(&elem(&1, 1))
  end
end
