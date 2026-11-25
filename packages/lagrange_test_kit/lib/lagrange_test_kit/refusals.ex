defmodule LagrangeTestKit.Refusals do
  @moduledoc """
  Refusals asserted by one pair of helpers (`testing/FR-1262`).
  `assert_forbidden/1` passes only on an Ash forbidden error, or on a page
  that shows the product's refusal text. `assert_invalid/2` passes only on an
  invalid error holding an error on `field:`, and, given `text:` and
  `locale:`, only when that error's message in the locale contains the text.
  Each fails on anything else, `:ok` included, and prints what it got.

  A result is `{:error, error}`, an error, an exception a call raised (pass
  the function: `assert_forbidden(fn -> Ash.create!(...) end)`), or for
  `assert_forbidden/1` a rendered page. The refusal text is `config
  :lagrange_test_kit, LagrangeTestKit.Refusals, forbidden_text:` (a string or
  regex, default `~r/not allowed|forbidden/i`); the catalog is `translate:`,
  `{Module, :function}` called with the message, its bindings and the
  locale, returning the text or nil, also given per call as `translate:`.
  """
  @moduledoc tier: :public

  import ExUnit.Assertions, only: [flunk: 1]

  @default_text ~r/not allowed|forbidden/i

  @doc "Passes on a forbidden error, or a page showing the refusal text; fails on anything else."
  @spec assert_forbidden(term()) :: term()
  def assert_forbidden(result) do
    case classify(result) do
      {:forbidden, error} ->
        error

      {:page, html} ->
        if refusal?(html),
          do: html,
          else:
            flunk("expected a refusal on the page (#{inspect(forbidden_text())}), got:\n#{html}")

      {_other, got} ->
        flunk("expected a forbidden error, got: #{inspect(got, pretty: true)}")
    end
  end

  @doc """
  Passes on an invalid error with an error on `field:`; with `text:` and
  `locale:`, only when that error's message in the locale contains `text`.
  """
  @spec assert_invalid(term(), keyword()) :: term()
  def assert_invalid(result, opts) do
    field = Keyword.fetch!(opts, :field)

    case classify(result) do
      {:invalid, error} ->
        case Enum.find(errors(error), &on?(&1, field)) do
          nil ->
            flunk(
              "expected an invalid error on #{inspect(field)}, got errors on " <>
                "#{inspect(Enum.map(errors(error), &fields/1))}: #{inspect(error, pretty: true)}"
            )

          found ->
            message!(found, field, opts)
            error
        end

      {_other, got} ->
        flunk(
          "expected an invalid error on #{inspect(field)}, got: #{inspect(got, pretty: true)}"
        )
    end
  end

  defp classify(fun) when is_function(fun, 0) do
    classify(fun.())
  rescue
    error -> classify({:error, error})
  end

  defp classify({:error, error}), do: classify_error(error)
  defp classify(html) when is_binary(html), do: {:page, html}

  defp classify(%{__exception__: true} = error), do: classify_error(error)
  defp classify(other), do: {:ok, other}

  defp classify_error(error) do
    case Ash.Error.to_error_class(error) do
      %Ash.Error.Forbidden{} = class -> {:forbidden, class}
      %Ash.Error.Invalid{} = class -> {:invalid, class}
      class -> {:error, class}
    end
  end

  defp errors(%{errors: errors}) when is_list(errors), do: errors
  defp errors(_error), do: []

  defp on?(error, field), do: field in fields(error)

  defp fields(%{field: field}) when not is_nil(field), do: [field]
  defp fields(%{fields: fields}) when is_list(fields), do: fields
  defp fields(_error), do: []

  defp message!(error, field, opts) do
    with text when is_binary(text) <- opts[:text] do
      locale = Keyword.fetch!(opts, :locale)
      {msgid, vars} = message(error)
      found = translate(msgid, vars, locale, opts[:translate])

      unless is_binary(found) and found =~ text do
        flunk(
          "#{inspect(field)}: in locale #{inspect(locale)} the message is #{inspect(found)} " <>
            "(msgid #{inspect(msgid)}), not one containing #{inspect(text)}"
        )
      end
    end
  end

  defp message(%{message: message, vars: vars}) when is_binary(message), do: {message, vars}
  defp message(%Ash.Error.Changes.Required{}), do: {"is required", []}
  defp message(error), do: {Exception.message(error), []}

  defp translate(msgid, vars, locale, given) do
    case given || Keyword.get(config(), :translate) do
      nil -> interpolate(msgid, vars)
      fun when is_function(fun, 3) -> fun.(msgid, vars, locale)
      {module, function} -> apply(module, function, [msgid, vars, locale])
    end
  end

  defp interpolate(msgid, vars) do
    Enum.reduce(vars, msgid, fn {key, value}, text ->
      String.replace(text, "%{#{key}}", to_string(value))
    end)
  end

  defp refusal?(html) do
    case forbidden_text() do
      %Regex{} = regex -> Regex.match?(regex, html)
      text -> String.contains?(html, text)
    end
  end

  defp forbidden_text, do: Keyword.get(config(), :forbidden_text, @default_text)

  defp config, do: LagrangeTestKit.Config.get_env(:lagrange_test_kit, __MODULE__, [])
end
