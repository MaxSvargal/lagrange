defmodule LagrangeTestKit.Refusals do
  @moduledoc """
  Refusals asserted by one pair of helpers (`testing/FR-1262`).
  `assert_forbidden/1` passes only on an Ash forbidden error, or on a screen's
  refusal: a `403` response, or a page that holds `data-refusal="forbidden"`
  or shows the product's refusal text. `assert_invalid/2` passes only on an
  invalid error holding an error on `field:`, and, given `text:` and
  `locale:`, only when that error's message in the locale contains the text.
  Each fails on anything else, `:ok` included, and prints what it got.

  A result is `{:error, error}`, an error, an exception a call raised (pass
  the function: `assert_forbidden(fn -> Ash.create!(...) end)`), or for
  `assert_forbidden/1` a rendered page or a response. The refusal text is
  `config :lagrange_test_kit, LagrangeTestKit.Refusals, forbidden_text:` (a
  string or regex, default `~r/not allowed|forbidden/i`). A message is
  rendered by the `translate:` option, else by that config's `translate:`,
  else by `config :lagrange_test_kit, translate_error:`: a function or
  `{module, function}` taking the message, its bindings and the locale, or
  `{message, bindings}` and the locale; without one the message is
  interpolated as written.
  """
  @moduledoc tier: :public

  import ExUnit.Assertions, only: [flunk: 1]

  @default_text ~r/not allowed|forbidden/i

  @doc "Passes on a forbidden error, or a screen's refusal; fails on anything else."
  @spec assert_forbidden(term()) :: term()
  def assert_forbidden(result) do
    case classify(result) do
      {:forbidden, error} ->
        error

      {:screen, refused} ->
        refused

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
        case Enum.filter(errors(error), &on?(&1, field)) do
          [] ->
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
  defp classify(%{__struct__: Plug.Conn, status: 403} = conn), do: {:screen, conn}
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

  defp message!(found, field, opts) do
    with {:ok, text} <- Keyword.fetch(opts, :text) do
      locale = Keyword.get(opts, :locale)

      rendered =
        for error <- found do
          {msgid, vars} = message(error)
          {msgid, translate(msgid, vars, locale, opts[:translate])}
        end

      unless Enum.any?(rendered, fn {_msgid, text_found} ->
               is_binary(text_found) and text_found =~ text
             end) do
        flunk(
          "#{inspect(field)}: in locale #{inspect(locale)} the message is " <>
            Enum.map_join(rendered, ", ", fn {msgid, text_found} ->
              "#{inspect(text_found)} (msgid #{inspect(msgid)})"
            end) <> ", not one containing #{inspect(text)}"
        )
      end
    end
  end

  defp message(%{message: message, vars: vars}) when is_binary(message), do: {message, vars}
  defp message(%Ash.Error.Changes.Required{}), do: {"is required", []}
  defp message(error), do: {Exception.message(error), []}

  defp translate(msgid, vars, locale, given) do
    case given || Keyword.get(config(), :translate) || translate_error() do
      nil ->
        interpolate(msgid, vars)

      fun when is_function(fun, 3) ->
        fun.(msgid, vars, locale)

      fun when is_function(fun, 2) ->
        fun.({msgid, Map.new(vars || [])}, locale)

      {module, function} ->
        if function_exported?(module, function, 3),
          do: apply(module, function, [msgid, vars, locale]),
          else: apply(module, function, [{msgid, Map.new(vars || [])}, locale])
    end
  end

  defp interpolate(msgid, vars) do
    Enum.reduce(vars || [], msgid, fn {key, value}, text ->
      String.replace(text, "%{#{key}}", to_string(value))
    end)
  end

  defp refusal?(html) do
    html =~ ~r/data-refusal=["']forbidden["']/ or
      case forbidden_text() do
        %Regex{} = regex -> Regex.match?(regex, html)
        text -> String.contains?(html, text)
      end
  end

  defp forbidden_text, do: Keyword.get(config(), :forbidden_text, @default_text)

  defp config, do: LagrangeTestKit.Config.get_env(:lagrange_test_kit, __MODULE__, [])

  defp translate_error, do: LagrangeTestKit.Config.get_env(:lagrange_test_kit, :translate_error)
end
