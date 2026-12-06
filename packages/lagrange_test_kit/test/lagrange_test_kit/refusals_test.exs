defmodule LagrangeTestKit.RefusalsTest do
  @moduledoc "`testing/FR-1262`: refusals are asserted by one pair of helpers."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Refusals

  @length "length must be less than or equal to %{max}"

  defp forbidden, do: {:error, Ash.Error.Forbidden.exception([])}

  defp too_long do
    {:error,
     Ash.Error.to_error_class(
       Ash.Error.Changes.InvalidAttribute.exception(
         field: :title,
         message: @length,
         vars: [max: 80]
       )
     )}
  end

  # A German catalog holding the length message only when `complete?`; a
  # missing message falls back to the English text, as Gettext does.
  defp catalog(complete?) do
    fn
      @length, _vars, "de" when complete? -> "ist zu lang"
      msgid, vars, _locale -> String.replace(msgid, "%{max}", to_string(vars[:max]))
    end
  end

  @tag subject: "testing/FR-1262/each-helper-passes-its-own-error"
  test "each helper passes on its own error" do
    assert %Ash.Error.Forbidden{} = assert_forbidden(forbidden())
    assert %Ash.Error.Invalid{} = assert_invalid(too_long(), field: :title)

    assert %Ash.Error.Invalid{} =
             assert_invalid(too_long(),
               field: :title,
               text: "lang",
               locale: "de",
               translate: catalog(true)
             )

    assert assert_forbidden(fn -> raise Ash.Error.Forbidden.exception([]) end)
    assert assert_forbidden("<p>You are not allowed to archive this note.</p>")
  end

  @tag scenario: "testing/FR-1262/S1"
  test "a forbidden error does not pass as invalid, nor :ok as either" do
    error =
      assert_raise ExUnit.AssertionError, fn -> assert_invalid(forbidden(), field: :title) end

    assert error.message =~ "expected an invalid error on :title"
    assert error.message =~ "Forbidden"

    error = assert_raise ExUnit.AssertionError, fn -> assert_forbidden(too_long()) end
    assert error.message =~ "Invalid"

    assert_raise ExUnit.AssertionError, ~r/got: :ok/, fn ->
      assert_forbidden(Process.get(:no_result, :ok))
    end

    assert_raise ExUnit.AssertionError, ~r/:ok/, fn ->
      assert_invalid(Process.get(:no_result, :ok), field: :title)
    end

    assert_raise ExUnit.AssertionError, ~r/errors on \[\[:title\]\]/, fn ->
      assert_invalid(too_long(), field: :body)
    end

    assert_raise ExUnit.AssertionError, ~r/refusal on the page/, fn ->
      assert_forbidden("<p>Archived.</p>")
    end
  end

  @tag scenario: "testing/FR-1262/S2"
  test "the message is checked in the locale" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        assert_invalid(too_long(),
          field: :title,
          text: "lang",
          locale: "de",
          translate: catalog(false)
        )
      end

    assert error.message =~ ":title"
    assert error.message =~ ~s(locale "de")
    assert error.message =~ "length must be less than or equal to 80"
  end

  @catalog %{"de" => %{"is required" => "ist erforderlich"}}

  defp too_long_of_five do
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
    assert_raise ExUnit.AssertionError, fn -> assert_forbidden(too_long_of_five()) end
    assert_raise ExUnit.AssertionError, fn -> assert_forbidden(fn -> {:ok, %{}} end) end
    assert %Ash.Error.Forbidden{} = assert_forbidden(forbidden())
    assert %Ash.Error.Invalid{} = assert_invalid(too_long_of_five(), field: :title)
  end

  @tag scenario: "testing/FR-1262/S2"
  test "the message is checked in the locale, naming the field, the locale and the message found" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        assert_invalid(too_long_of_five(),
          field: :title,
          text: "lang",
          locale: "de",
          translate: &translate/2
        )
      end

    assert error.message =~ ":title"
    assert error.message =~ ~s("de")
    assert error.message =~ "length must be less than or equal to 5"

    assert_raise ExUnit.AssertionError, fn -> assert_invalid(too_long_of_five(), field: :body) end

    assert %Ash.Error.Invalid{} =
             assert_invalid(too_long_of_five(),
               field: :title,
               text: "less than or equal to 5",
               locale: "en",
               translate: &translate/2
             )
  end

  @tag subject: "testing/FR-1262/a-marked-page-passes"
  test "a page marked data-refusal=forbidden passes as forbidden" do
    assert assert_forbidden(~s(<div data-refusal="forbidden">Nein</div>))
  end
end
