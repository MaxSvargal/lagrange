defmodule Gatehouse.OpenSpec.ProtectedPaths.Words do
  @moduledoc """
  Splits a shell command into tokens by POSIX quoting (single, double,
  backslash), without compiling any part of the text into a pattern
  (`verification/FR-1209`). The tokens are:

    * `{:word, text, expandable}` - a word with quotes removed; `expandable`
      is true when it holds an unquoted glob character or `~`, or a
      `$` or backtick outside single quotes
    * `{:op, :sep}` - `;`, `&&`, `||`, `|`, `&` or a newline
    * `{:op, :push}` and `{:op, :pop}` - `(` and `)`
    * `{:redir, :target}` - a redirection whose next word is a write target
    * `{:redir, :skip}` - a redirection whose next word is not (input, a
      here-string, a descriptor copy)

  A heredoc body is data and is dropped. `:error` means the text cannot be
  split (an unbalanced quote).
  """

  @type token ::
          {:word, String.t(), boolean()}
          | {:op, :sep | :push | :pop}
          | {:redir, :target | :skip}

  @spec tokens(String.t()) :: {:ok, [token()]} | :error
  def tokens(text) when is_binary(text) do
    case lex(text, %{tokens: [], word: nil, exp: false, heredocs: []}) do
      {:ok, st} -> {:ok, Enum.reverse(flush(st).tokens)}
      :error -> :error
    end
  end

  defp flush(%{word: nil} = st), do: st

  defp flush(%{word: word, exp: exp, tokens: tokens} = st),
    do: %{st | tokens: [{:word, word, exp} | tokens], word: nil, exp: false}

  defp emit(st, token), do: %{flush(st) | tokens: [token | flush(st).tokens]}

  defp add(st, text, exp \\ false),
    do: %{st | word: (st.word || "") <> text, exp: st.exp or exp}

  defp lex("", st), do: {:ok, st}

  # A comment runs to the end of the line.
  defp lex("#" <> rest, %{word: nil} = st) do
    lex(String.replace(rest, ~r/\A[^\n]*/, ""), st)
  end

  defp lex("\\\n" <> rest, st), do: lex(rest, st)
  defp lex("\\" <> <<c::utf8, rest::binary>>, st), do: lex(rest, add(st, <<c::utf8>>))
  defp lex("\\" <> rest, st), do: lex(rest, add(st, rest))

  defp lex(<<c, rest::binary>>, st) when c in [?\s, ?\t, ?\r], do: lex(rest, flush(st))

  defp lex("\n" <> rest, st) do
    st = emit(st, {:op, :sep})
    {rest, st} = heredoc_bodies(rest, st)
    lex(rest, st)
  end

  defp lex("'" <> rest, st) do
    case :binary.split(rest, "'") do
      [body, rest] -> lex(rest, add(st, body))
      _ -> :error
    end
  end

  defp lex("\"" <> rest, st), do: double(rest, st)

  defp lex("$(" <> rest, st), do: balanced(rest, "$(", ")", st)
  defp lex("${" <> rest, st), do: balanced(rest, "${", "}", st)
  defp lex("$" <> rest, st), do: lex(rest, add(st, "$", true))

  defp lex("`" <> rest, st) do
    case :binary.split(rest, "`") do
      [body, rest] -> lex(rest, add(st, "`" <> body <> "`", true))
      _ -> :error
    end
  end

  defp lex("&&" <> rest, st), do: lex(rest, emit(st, {:op, :sep}))
  defp lex("||" <> rest, st), do: lex(rest, emit(st, {:op, :sep}))
  defp lex("&>>" <> rest, st), do: lex(rest, emit(st, {:redir, :target}))
  defp lex("&>" <> rest, st), do: lex(rest, emit(st, {:redir, :target}))
  defp lex("&" <> rest, st), do: lex(rest, emit(st, {:op, :sep}))
  defp lex("|&" <> rest, st), do: lex(rest, emit(st, {:op, :sep}))
  defp lex("|" <> rest, st), do: lex(rest, emit(st, {:op, :sep}))
  defp lex(";" <> rest, st), do: lex(rest, emit(st, {:op, :sep}))
  defp lex("(" <> rest, st), do: lex(rest, emit(st, {:op, :push}))
  defp lex(")" <> rest, st), do: lex(rest, emit(st, {:op, :pop}))

  defp lex(">" <> rest, st) do
    st = drop_fd(st)

    cond do
      String.starts_with?(rest, ">") ->
        lex(String.slice(rest, 1..-1//1), emit(st, {:redir, :target}))

      String.starts_with?(rest, "|") ->
        lex(String.slice(rest, 1..-1//1), emit(st, {:redir, :target}))

      String.starts_with?(rest, "&") ->
        descriptor(String.slice(rest, 1..-1//1), st)

      true ->
        lex(rest, emit(st, {:redir, :target}))
    end
  end

  defp lex("<<<" <> rest, st), do: lex(rest, emit(drop_fd(st), {:redir, :skip}))

  defp lex("<<" <> rest, st) do
    st = drop_fd(st)
    rest = String.trim_leading(rest, "-")

    case delimiter(String.trim_leading(rest, " "), "") do
      {:ok, delim, rest} -> lex(rest, %{st | heredocs: st.heredocs ++ [delim]})
      :error -> :error
    end
  end

  defp lex("<" <> rest, st), do: lex(rest, emit(drop_fd(st), {:redir, :skip}))

  defp lex(<<c, rest::binary>>, st) when c in [?*, ??, ?[, ?{],
    do: lex(rest, add(st, <<c>>, true))

  defp lex("~" <> rest, %{word: nil} = st), do: lex(rest, add(st, "~", true))

  defp lex(<<c::utf8, rest::binary>>, st), do: lex(rest, add(st, <<c::utf8>>))
  defp lex(<<c, rest::binary>>, st), do: lex(rest, add(st, <<c>>))

  defp drop_fd(%{word: word} = st) when is_binary(word) do
    if word != "" and Enum.all?(String.to_charlist(word), &(&1 in ?0..?9)),
      do: %{st | word: nil, exp: false},
      else: flush(st)
  end

  defp drop_fd(st), do: st

  # `>&2` and `>&-` copy a descriptor; `>&file` writes a file.
  defp descriptor(rest, st) do
    word = rest |> String.split([" ", "\t", "\n", ";", "&", "|", ")"], parts: 2) |> hd()

    if word == "" or word == "-" or Enum.all?(String.to_charlist(word), &(&1 in ?0..?9)),
      do: lex(rest, emit(st, {:redir, :skip})),
      else: lex(rest, emit(st, {:redir, :target}))
  end

  defp delimiter("", ""), do: :error

  defp delimiter(<<c, _::binary>> = rest, acc)
       when c in [?\s, ?\t, ?\n, ?;, ?&, ?|, ?<, ?>, ?)] do
    if acc == "", do: :error, else: {:ok, acc, rest}
  end

  defp delimiter("", acc), do: {:ok, acc, ""}

  defp delimiter(<<q, rest::binary>>, acc) when q in [?', ?"] do
    case :binary.split(rest, <<q>>) do
      [body, rest] -> delimiter(rest, acc <> body)
      _ -> :error
    end
  end

  defp delimiter("\\" <> <<c::utf8, rest::binary>>, acc), do: delimiter(rest, acc <> <<c::utf8>>)
  defp delimiter(<<c::utf8, rest::binary>>, acc), do: delimiter(rest, acc <> <<c::utf8>>)
  defp delimiter(<<c, rest::binary>>, acc), do: delimiter(rest, acc <> <<c>>)

  # Lines up to each pending delimiter are data.
  defp heredoc_bodies(rest, %{heredocs: []} = st), do: {rest, st}

  defp heredoc_bodies(rest, %{heredocs: [delim | more]} = st) do
    heredoc_bodies(drop_body(rest, delim), %{st | heredocs: more})
  end

  defp drop_body("", _delim), do: ""

  defp drop_body(rest, delim) do
    {line, tail} =
      case :binary.split(rest, "\n") do
        [line, tail] -> {line, tail}
        [line] -> {line, ""}
      end

    if String.trim(line) == delim or String.trim_leading(line, "\t") == delim,
      do: tail,
      else: drop_body(tail, delim)
  end

  defp double("", _st), do: :error
  defp double("\"" <> rest, st), do: lex(rest, %{st | word: st.word || ""})

  defp double("\\" <> <<c::utf8, rest::binary>>, st) when c in [?", ?\\, ?$, ?`],
    do: double(rest, add(st, <<c::utf8>>))

  defp double("\\\n" <> rest, st), do: double(rest, st)
  defp double("$" <> rest, st), do: double(rest, add(st, "$", true))
  defp double("`" <> rest, st), do: double(rest, add(st, "`", true))
  defp double(<<c::utf8, rest::binary>>, st), do: double(rest, add(st, <<c::utf8>>))
  defp double(<<c, rest::binary>>, st), do: double(rest, add(st, <<c>>))

  # `$(...)` and `${...}` outside quotes: consumed to the matching close.
  defp balanced(rest, open, close, st) do
    case take_balanced(rest, String.at(open, -1), close, 1, "") do
      {:ok, body, rest} -> lex(rest, add(st, open <> body <> close, true))
      :error -> :error
    end
  end

  defp take_balanced("", _o, _c, _d, _acc), do: :error

  defp take_balanced(<<c, rest::binary>>, o, close, depth, acc) do
    ch = <<c>>

    cond do
      ch == close and depth == 1 -> {:ok, acc, rest}
      ch == close -> take_balanced(rest, o, close, depth - 1, acc <> ch)
      ch == o -> take_balanced(rest, o, close, depth + 1, acc <> ch)
      true -> take_balanced(rest, o, close, depth, acc <> ch)
    end
  end
end
