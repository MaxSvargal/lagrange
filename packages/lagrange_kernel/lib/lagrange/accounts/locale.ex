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

  defp orphaned(value) do
    key = {__MODULE__, :orphaned, value}

    unless :persistent_term.get(key, false) do
      :persistent_term.put(key, true)
      Logger.warning("a stored language #{inspect(value)} is not declared; reading it as English")
    end
  end
end
