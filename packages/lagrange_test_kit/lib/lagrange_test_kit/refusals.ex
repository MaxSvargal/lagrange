defmodule LagrangeTestKit.Refusals do
  @moduledoc """
  The two refusal assertions (`testing/FR-1262`): `assert_forbidden/1` for an
  Ash forbidden error or a screen's refusal, `assert_invalid/2` for an invalid
  error on one field, with its message checked in a locale.

  A screen refusal is a `403` response or rendered HTML that holds
  `data-refusal="forbidden"`. A message is rendered by the `translate:` option,
  else by `config :lagrange_test_kit, translate_error: {module, function}`,
  called with `{template, vars}` and the locale; without either the template
  is interpolated as written.
  """
  @moduledoc tier: :public

  import ExUnit.Assertions

  @doc "Passes only on a forbidden error or a screen's refusal; returns the error."
  @spec assert_forbidden(term()) :: term()
  def assert_forbidden(result) do
    case refusal(result) do
      %Ash.Error.Forbidden{} = error -> error
      {:screen, refused} -> refused
      _other -> flunk("expected a forbidden refusal, got:\n" <> inspect(result, pretty: true))
    end
  end

  @doc """
  Passes only on an invalid error with an error on `field:`; with `text:` and
  `locale:`, only when that error's message in the locale contains the text.
  Returns the field's errors.
  """
  @spec assert_invalid(term(), keyword()) :: [Exception.t()]
  def assert_invalid(result, opts) do
    field = Keyword.fetch!(opts, :field)

    case refusal(result) do
      %Ash.Error.Invalid{errors: errors} ->
        case Enum.filter(errors, &(field in fields(&1))) do
          [] ->
            flunk(
              "expected an invalid error on #{inspect(field)}, got errors on " <>
                "#{inspect(Enum.flat_map(errors, &fields/1))}:\n" <> inspect(result, pretty: true)
            )

          found ->
            text!(found, field, opts)
            found
        end

      _other ->
        flunk(
          "expected an invalid error on #{inspect(field)}, got:\n" <>
            inspect(result, pretty: true)
        )
    end
  end

  defp text!(found, field, opts) do
    case Keyword.fetch(opts, :text) do
      :error ->
        :ok

      {:ok, text} ->
        locale = Keyword.get(opts, :locale)
        messages = Enum.map(found, &message(&1, locale, opts))

        unless Enum.any?(messages, &String.contains?(&1, text)),
          do:
            flunk(
              "expected the message on #{inspect(field)} in locale #{inspect(locale)} " <>
                "to contain #{inspect(text)}, found: #{inspect(messages)}"
            )
    end
  end

  defp refusal({:error, error}), do: refusal(error)
  defp refusal(%Plug.Conn{status: 403} = conn), do: {:screen, conn}

  defp refusal(html) when is_binary(html) do
    if html =~ ~r/data-refusal=["']forbidden["']/, do: {:screen, html}, else: html
  end

  defp refusal(%Ash.Error.Forbidden{} = error), do: error
  defp refusal(%Ash.Error.Invalid{} = error), do: error

  defp refusal(error) when is_exception(error) do
    case Ash.Error.to_error_class(error) do
      %Ash.Error.Forbidden{} = class -> class
      %Ash.Error.Invalid{} = class -> class
      _other -> error
    end
  end

  defp refusal(other), do: other

  defp fields(error) do
    [Map.get(error, :field) | List.wrap(Map.get(error, :fields))]
    |> Enum.reject(&is_nil/1)
  end

  defp message(error, locale, opts) do
    template =
      case Map.get(error, :message) do
        message when is_binary(message) -> message
        _none -> Exception.message(error)
      end

    vars = Map.new(Map.get(error, :vars) || [])

    case Keyword.get(opts, :translate) || configured() do
      nil -> interpolate(template, vars)
      {module, function} -> apply(module, function, [{template, vars}, locale])
      translate when is_function(translate, 2) -> translate.({template, vars}, locale)
    end
  end

  defp configured,
    do: LagrangeTestKit.Config.get_env(:lagrange_test_kit, :translate_error)

  defp interpolate(template, vars) do
    Regex.replace(~r/%\{(\w+)\}/, template, fn whole, key ->
      case Enum.find(vars, fn {name, _value} -> to_string(name) == key end) do
        {_name, value} -> to_string(value)
        nil -> whole
      end
    end)
  end
end
