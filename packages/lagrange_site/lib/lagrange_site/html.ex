defmodule LagrangeSite.Html do
  @moduledoc """
  Reads one attribute off a parsed element's `[{name, value}]` list.

  Two matching rules, because the callers read two kinds of markup:

    * `attribute/2` matches the name exactly. The design and materializer
      modules read markup this platform wrote or normalised, where the
      `data-*` names are lower-case by construction.
    * `attribute/3` with `:case_insensitive` downcases each key before
      comparing and answers only a binary value. The reference modules read
      a stranger's site, where `HREF` and `Rel` are both legal spellings.

  The first match wins in both, and a missing attribute is `nil`.
  """
  @moduledoc tier: :public

  @type attrs :: [{String.t(), term()}]

  @doc "The value of the first attribute named exactly `name`, or `nil`."
  @spec attribute(attrs(), String.t()) :: term() | nil
  def attribute(attrs, name) do
    Enum.find_value(attrs, fn
      {^name, value} -> value
      _other -> nil
    end)
  end

  @doc """
  The first binary value whose downcased key equals `name`, or `nil`.

  `name` is expected in lower case already; it is not itself downcased.
  """
  @spec attribute(attrs(), String.t(), :case_insensitive) :: String.t() | nil
  def attribute(attrs, name, :case_insensitive) do
    Enum.find_value(attrs, fn {key, value} ->
      if String.downcase(key) == name and is_binary(value), do: value
    end)
  end
end
