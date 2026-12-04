defmodule LagrangeTestKit.RefusalsTest do
  use ExUnit.Case, async: true

  import LagrangeTestKit.Refusals

  @catalog %{"de" => %{"is required" => "ist erforderlich"}}

  defp forbidden, do: {:error, Ash.Error.Forbidden.exception([])}

  defp too_long do
    error =
      Ash.Error.Changes.InvalidAttribute.exception(
        field: :title,
        message: "length must be less than or equal to %{max}",
        vars: [max: 5]
      )

    {:error, Ash.Error.Invalid.exception(errors: [error])}
  end

  defp translate({template, vars}, locale) do
    text = get_in(@catalog, [locale, template]) || template

    Enum.reduce(vars, text, fn {key, value}, text ->
      String.replace(text, "%{#{key}}", to_string(value))
    end)
  end

  @tag scenario: "testing/FR-1262/S1"
  test "a forbidden error does not pass as invalid, and prints the error" do
    error =
      assert_raise ExUnit.AssertionError, fn -> assert_invalid(forbidden(), field: :title) end

    assert error.message =~ "Ash.Error.Forbidden"
    assert_raise ExUnit.AssertionError, fn -> assert_forbidden(too_long()) end
    assert_raise ExUnit.AssertionError, fn -> assert_forbidden({:ok, %{}}) end
    assert %Ash.Error.Forbidden{} = assert_forbidden(forbidden())
    assert [_error] = assert_invalid(too_long(), field: :title)
  end

  @tag scenario: "testing/FR-1262/S2"
  test "the message is checked in the locale, naming the field, the locale and the message found" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        assert_invalid(too_long(),
          field: :title,
          text: "lang",
          locale: "de",
          translate: &translate/2
        )
      end

    assert error.message =~ ":title"
    assert error.message =~ ~s("de")
    assert error.message =~ "length must be less than or equal to 5"

    assert_raise ExUnit.AssertionError, fn -> assert_invalid(too_long(), field: :body) end

    assert [_error] =
             assert_invalid(too_long(),
               field: :title,
               text: "less than or equal to 5",
               locale: "en",
               translate: &translate/2
             )
  end
end
