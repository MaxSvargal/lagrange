defmodule Lagrange.Engine.Roles.Reply do
  @moduledoc """
  Reading a model's "JSON only" answer.

  Extracted from the Planner when the Coder became the second
  role to need it. The extraction is not tidiness: the fence-stripping below is
  a **judgment about what counts as a well-formed reply**, and two roles each
  making that judgment would eventually make it differently -- one accepting a
  fenced block and the next failing a run over one, for the same model on the
  same day.

  ## The fence strip is not politeness towards a sloppy model

  A fenced block is the single most common shape of a reply to "JSON only", so
  treating it as a parse failure would turn the most likely *successful*
  response into a run failure. Anything else still fails, loudly, with the raw
  text attached -- a plan that failed to parse must not be coerced into a
  plan-shaped map, because that hands the next role a plan nobody wrote.

  ## Neither is prose around a complete object

  A role that explored the checkout with tools tends to end its turn by saying
  what it found, then giving the object: a sentence of findings, a blank line,
  and a complete plan. A decode that reads from byte 0 refuses that with
  `%Jason.DecodeError{position: 0}` and stops the run during planning over a
  plan the model wrote in full.

  So when the whole reply is not JSON, the first balanced object that begins a
  line and decodes to a map is the reply. That invents nothing -- every byte of
  it is the model's, and the prose around it is dropped, not merged in. What it
  deliberately does not do is close an object the model left open: a reply cut
  short is still refused with the original error, and `Lagrange.Engine.Roles.Reask`
  is what asks again.
  """
  @moduledoc tier: :public

  @doc """
  Decodes a model reply that was asked for JSON, tolerating a code fence.

  Returns `{:error, {:not_a_json_object, term}}` for valid JSON that is not an
  object: a list or a bare string decodes cleanly and is still not something a
  role can read fields off.
  """
  @spec decode(term()) :: {:ok, map()} | {:error, term()}
  def decode(text) when is_binary(text) do
    trimmed = String.trim(text)

    trimmed
    |> strip_fence()
    |> Jason.decode()
    |> case do
      {:ok, decoded} when is_map(decoded) -> {:ok, decoded}
      {:ok, other} -> {:error, {:not_a_json_object, other}}
      {:error, reason} -> embedded_object(trimmed, reason)
    end
  end

  def decode(other), do: {:error, {:not_text, other}}

  @doc """
  The sentence a decoded reply wrote for a person, trimmed, or `nil`.

  ⚠️ One function, because it was three: `statement/1` and `plan_summary/1`
  inside `Lagrange.Engine.Roles.Base` -- the same body twice, under two names
  because one read a plan and the other an output -- and a third copy in
  `Planner`. They are one question: *did the model write a summary worth
  showing?* String keys throughout: a plan is a `:map` attribute that has been
  through PostgreSQL on every path but the first, so an atom read here would
  work on the turn that wrote it and answer nothing on the stage that resumes.

  The reply is already decoded when this runs -- reading it a second time would
  be decoding twice.
  """
  @spec summary(term()) :: String.t() | nil
  def summary(decoded) when is_map(decoded) do
    case Map.get(decoded, "summary") do
      text when is_binary(text) ->
        case String.trim(text) do
          "" -> nil
          trimmed -> trimmed
        end

      _absent ->
        nil
    end
  end

  def summary(_absent), do: nil

  @doc """
  Whether one item of a reply's list states the keys it must.

  ⚠️ Also one function that was two: `Coder.complete_file?/1` and
  `Designer.described?/1` asked the same question of a file and of a surface.
  The difference worth keeping is the second argument -- a file's `contents`
  must be a string and may legitimately be empty, while a surface's `intent`
  may not -- so emptiness is a per-key decision the caller makes, not a rule
  baked in here.
  """
  @spec stated?(term(), [String.t()], [String.t()]) :: boolean()
  def stated?(item, non_empty, may_be_empty \\ [])

  def stated?(item, non_empty, may_be_empty) when is_map(item) do
    Enum.all?(non_empty, &match?({:ok, <<_, _::binary>>}, Map.fetch(item, &1))) and
      Enum.all?(may_be_empty, fn key -> is_binary(Map.get(item, key)) end)
  end

  def stated?(_item, _non_empty, _may_be_empty), do: false

  # ⚠️ `LagrangeWeb.Shell.PartialJson.complete/1` judges fences the
  # same way on purpose, without calling this: this one is all-or-nothing control
  # flow, that one salvages a half-arrived reply. Change both.
  #
  # Candidates are only the braces that open a line, so a long reply is not
  # scanned once per brace; the first candidate is the outermost object.
  defp embedded_object(text, reason) do
    ~r/^[ \t]*\{/m
    |> Regex.scan(text, return: :index)
    |> Enum.find_value({:error, reason}, fn [{start, length}] ->
      brace = start + length - 1

      with {:ok, span} <- balanced(binary_part(text, brace, byte_size(text) - brace)),
           {:ok, decoded} when is_map(decoded) <- Jason.decode(span) do
        {:ok, decoded}
      else
        _not_this_one -> nil
      end
    end)
  end

  # The object that opens `text`, up to its matching brace, reading strings and
  # escapes so a brace inside a value does not count. Byte-wise is safe: no
  # UTF-8 continuation byte equals `{`, `}`, `"` or a backslash.
  defp balanced(text), do: balanced(text, 0, 0, false, false, text)

  defp balanced(<<>>, _at, _depth, _in_string, _escaped, _text), do: :error

  defp balanced(<<_, rest::binary>>, at, depth, true, true, text),
    do: balanced(rest, at + 1, depth, true, false, text)

  defp balanced(<<?\\, rest::binary>>, at, depth, true, false, text),
    do: balanced(rest, at + 1, depth, true, true, text)

  defp balanced(<<?", rest::binary>>, at, depth, in_string, false, text),
    do: balanced(rest, at + 1, depth, not in_string, false, text)

  defp balanced(<<_, rest::binary>>, at, depth, true, false, text),
    do: balanced(rest, at + 1, depth, true, false, text)

  defp balanced(<<?{, rest::binary>>, at, depth, false, _escaped, text),
    do: balanced(rest, at + 1, depth + 1, false, false, text)

  defp balanced(<<?}, _rest::binary>>, at, 1, false, _escaped, text),
    do: {:ok, binary_part(text, 0, at + 1)}

  defp balanced(<<?}, rest::binary>>, at, depth, false, _escaped, text),
    do: balanced(rest, at + 1, depth - 1, false, false, text)

  defp balanced(<<_, rest::binary>>, at, depth, false, _escaped, text),
    do: balanced(rest, at + 1, depth, false, false, text)

  defp strip_fence("```" <> rest) do
    rest
    |> String.split("\n", parts: 2)
    |> case do
      [_language, body] -> body |> String.reverse() |> strip_trailing_fence() |> String.reverse()
      [only] -> only
    end
  end

  defp strip_fence(text), do: text

  defp strip_trailing_fence(reversed) do
    case String.trim_leading(reversed) do
      "```" <> rest -> rest
      _ -> reversed
    end
  end
end
