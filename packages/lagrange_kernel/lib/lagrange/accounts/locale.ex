defmodule Lagrange.Accounts.Locale do
  @moduledoc """
  The closed set of languages a person can read the product in: English
  and those the product declares in its `locales` section (`accounts/FR-010`).

  A type rather than a string, so an unsupported language cannot reach the
  renderer and produce a half-translated screen. The set is read at run time,
  so a declared language changes no platform module. A stored value the
  product no longer declares reads as English and is logged once.
  """
  @moduledoc tier: :public
  use Ash.Type

  require Logger

  @type t :: atom()

  @impl Ash.Type
  def storage_type(_constraints), do: :string

  @impl Ash.Type
  def cast_input(nil, _constraints), do: {:ok, nil}

  def cast_input(value, _constraints) do
    case match(value) do
      {:ok, locale} -> {:ok, locale}
      :error -> {:error, message: "is not a language this product offers", value: value}
    end
  end

  @impl Ash.Type
  def cast_stored(nil, _constraints), do: {:ok, nil}

  def cast_stored(value, _constraints) do
    case match(value) do
      {:ok, locale} ->
        {:ok, locale}

      :error ->
        orphaned(value)
        {:ok, default()}
    end
  end

  @impl Ash.Type
  def dump_to_native(nil, _constraints), do: {:ok, nil}
  def dump_to_native(value, _constraints) when is_atom(value), do: {:ok, Atom.to_string(value)}
  def dump_to_native(value, _constraints) when is_binary(value), do: {:ok, value}
  def dump_to_native(_value, _constraints), do: :error

  @doc "English, then the product's declared languages."
  @spec values() :: [t()]
  def values, do: Lagrange.Config.locales()

  @doc "`{:ok, locale}` for a value in `values/0`, given as an atom or its string, else `:error`."
  @spec match(term()) :: {:ok, t()} | :error
  def match(value) when value in [:en, "en"], do: {:ok, :en}

  def match(value) when is_atom(value) or is_binary(value) do
    text = to_string(value)

    case Enum.find(values(), &(Atom.to_string(&1) == text)) do
      nil -> :error
      locale -> {:ok, locale}
    end
  end

  def match(_value), do: :error

  @doc "Selects a supported language from an Accept-Language header."
  @spec from_accept_language(String.t() | nil) :: t()
  def from_accept_language(header) when is_binary(header) do
    header
    |> String.split(",")
    |> Enum.with_index()
    |> Enum.flat_map(&language_entry/1)
    |> Enum.sort_by(fn {quality, index, _locale} -> {-quality, index} end)
    |> case do
      [{_quality, _index, locale} | _] -> locale
      [] -> default()
    end
  end

  def from_accept_language(_header), do: default()

  @doc "The language's name in itself, as the product declares it."
  @spec label(t()) :: String.t() | nil
  def label(locale), do: Lagrange.Config.locale_name(locale, :name)

  @doc "The language a person reads when nothing says otherwise."
  @spec default() :: :en
  def default, do: :en

  @doc "Records `locale` as the language of the request this process serves."
  @spec put_current(t()) :: t() | nil
  def put_current(locale), do: Process.put(__MODULE__, locale)

  @doc "The language `put_current/1` recorded in this process, or `fallback`."
  @spec current(t() | nil) :: t()
  def current(fallback \\ nil), do: Process.get(__MODULE__) || fallback || default()

  defp language_entry({raw, index}) do
    [tag | params] = raw |> String.split(";") |> Enum.map(&String.trim/1)
    primary = tag |> String.split("-", parts: 2) |> hd() |> String.downcase(:ascii)

    with {:ok, locale} <- match(primary),
         quality when quality > 0 <- language_quality(params) do
      [{quality, index, locale}]
    else
      _ -> []
    end
  end

  defp language_quality(params) do
    Enum.find_value(params, 1.0, fn param ->
      case String.split(param, "=", parts: 2) do
        [key, value] -> if String.downcase(String.trim(key), :ascii) == "q", do: q_value(value)
        _ -> nil
      end
    end)
  end

  defp q_value(value) do
    case Float.parse(String.trim(value)) do
      {q, ""} when q >= 0 and q <= 1 -> q
      _ -> 0.0
    end
  end

  defp orphaned(value) do
    key = {__MODULE__, :orphaned, value}

    unless :persistent_term.get(key, false) do
      :persistent_term.put(key, true)
      Logger.warning("a stored language #{inspect(value)} is not declared; reading it as English")
    end
  end
end
