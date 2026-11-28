defmodule LagrangeAdminWeb.Format do
  @moduledoc """
  How the admin writes a time, a count and a refusal on every screen. Times
  are UTC, so operators in other zones read the same value.
  """
  @moduledoc tier: :public

  @doc "A time to the minute, as `YYYY-MM-DD HH:MM UTC`, or `nil`."
  @spec datetime(DateTime.t() | NaiveDateTime.t() | nil) :: String.t() | nil
  def datetime(nil), do: nil
  def datetime(at), do: Calendar.strftime(at, "%Y-%m-%d %H:%M UTC")

  @doc "A time to the second, for a run's timeline, or `nil`."
  @spec precise(DateTime.t() | NaiveDateTime.t() | nil) :: String.t() | nil
  def precise(nil), do: nil
  def precise(at), do: Calendar.strftime(at, "%Y-%m-%d %H:%M:%S UTC")

  @doc "A day, as `YYYY-MM-DD`, or a dash."
  @spec date(DateTime.t() | NaiveDateTime.t() | Date.t() | nil) :: String.t()
  def date(nil), do: "—"
  def date(at), do: Calendar.strftime(at, "%Y-%m-%d")

  @doc "A whole number with thousands separated: `1,234,567`."
  @spec number(integer()) :: String.t()
  def number(n) when is_integer(n) do
    n
    |> Integer.to_string()
    |> String.reverse()
    |> String.replace(~r/(\d{3})(?=\d)/, "\\1,")
    |> String.reverse()
  end

  @doc """
  An amount in US dollars: a number to the cent, a `Decimal` at its own
  scale, a decimal string as written. `nil` reads as `:empty`, a dash by
  default.
  """
  @spec usd(number() | Decimal.t() | String.t() | nil, keyword()) :: String.t()
  def usd(value, opts \\ [])
  def usd(nil, opts), do: empty(opts)
  def usd(%Decimal{} = value, _opts), do: "$" <> Decimal.to_string(value, :normal)
  def usd(value, _opts) when is_binary(value), do: "$" <> value
  def usd(value, _opts), do: "$" <> :erlang.float_to_binary(value * 1.0, decimals: 2)

  @doc "Milliseconds: `N ms` under a second, `N.N s` under a minute, then `N.N min`."
  @spec duration(number() | nil, keyword()) :: String.t()
  def duration(ms, opts \\ [])
  def duration(nil, opts), do: empty(opts)
  def duration(ms, _opts) when ms < 1000, do: "#{round(ms)} ms"
  def duration(ms, _opts) when ms < 60_000, do: "#{Float.round(ms / 1000, 1)} s"
  def duration(ms, _opts), do: "#{Float.round(ms / 60_000, 1)} min"

  @doc "A 0..1 rate as a percentage to one decimal."
  @spec percent(number() | nil, keyword()) :: String.t()
  def percent(rate, opts \\ [])
  def percent(nil, opts), do: empty(opts)
  def percent(rate, _opts), do: "#{Float.round(rate * 100.0, 1)}%"

  defp empty(opts), do: Keyword.get(opts, :empty, "—")

  @doc "The colour a state is shown in, on every badge and progress mark."
  @spec tone(atom()) :: :success | :error | :warning | :info | :neutral
  def tone(state) when state in [:completed, :published, :active, :done, :kept], do: :success
  def tone(state) when state in [:failed, :offboarding], do: :error

  def tone(state)
      when state in [:cancelled, :expired, :draft, :suspended, :abandoned, :reverted, :paused],
      do: :warning

  def tone(state) when state in [:current, :running, :admitted, :awaiting_input, :stranded],
    do: :info

  def tone(_state), do: :neutral

  @doc """
  The refusals of a submitted `AshPhoenix.Form` that no input among `shown`,
  the fields the dialog draws an input for, displays: those naming no field,
  and those on any other field, prefixed by its name. `nil` when none.
  Without `shown`, every refusal.
  """
  @spec form_error(Phoenix.HTML.Form.t(), [atom()]) :: String.t() | nil
  def form_error(%Phoenix.HTML.Form{source: %{source: %{errors: errors}}}, shown \\ []) do
    case Enum.reject(errors, &(Map.get(&1, :field) in shown)) do
      [] -> nil
      unplaced -> unplaced |> Enum.map(&unplaced/1) |> Enum.uniq() |> Enum.join("; ")
    end
  end

  defp unplaced(%{field: field} = error) when is_atom(field) and not is_nil(field),
    do: Phoenix.Naming.humanize(field) <> " " <> error(error)

  defp unplaced(error), do: error(error)

  @doc """
  A refusal as the operator reads it: each error's own message, not the
  error class's, and "you may not do that." for a policy's refusal.
  """
  @spec error(term()) :: String.t()
  def error(%{errors: [_ | _] = errors}),
    do: errors |> Enum.map(&error/1) |> Enum.uniq() |> Enum.join("; ")

  def error(%Ash.Error.Forbidden{}), do: "you may not do that."
  def error(%Ash.Error.Forbidden.Policy{}), do: "you may not do that."

  def error(%{message: message} = error) when is_exception(error) and is_binary(message),
    do: interpolate(message, Map.get(error, :vars) || [])

  def error(error) when is_exception(error), do: Exception.message(error)
  def error(error) when is_binary(error), do: error
  def error(error), do: inspect(error)

  defp interpolate(message, vars) do
    Enum.reduce(vars, message, fn {key, value}, text ->
      String.replace(text, "%{#{key}}", to_string(value))
    end)
  end
end
