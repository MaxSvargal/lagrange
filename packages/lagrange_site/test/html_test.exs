defmodule LagrangeSite.HtmlTest do
  @moduledoc """
  `LagrangeSite.Html.attribute/2,3` against the private copies they replaced
  (task 4.1 of `delete-dead-code-and-keep-one-copy-of-each-helper`).

  The reference bodies below are those copies verbatim: the exact form shared
  by `content_model.ex`, `bind.ex`, `document.ex` and `slots.ex`, and the
  case-insensitive form `nav.ex` carried. `capture.ex`'s copy differed from
  `nav.ex`'s only in not requiring a binary value; a parsed attribute value is
  always a binary, so the two agree on every list a parser produces.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- an HTML attribute is read by one exact rule and one case-insensitive rule
  use ExUnitProperties

  alias LagrangeSite.Html

  defp exact_reference(attrs, name) do
    Enum.find_value(attrs, fn
      {^name, value} -> value
      _other -> nil
    end)
  end

  defp case_insensitive_reference(attrs, name) do
    Enum.find_value(attrs, fn {key, value} ->
      if String.downcase(key) == name and is_binary(value), do: value
    end)
  end

  # Few names, mixed case, so lists repeat names and hit every spelling.
  defp name, do: member_of(~w(href HREF Href rel REL src data-entity DATA-ENTITY id))

  defp value, do: one_of([string(:alphanumeric), constant(nil), constant("")])

  defp attrs, do: list_of(tuple({name(), value()}), max_length: 6)

  @tag subject: "LagrangeSite.Html.attribute/2/exact-form-agrees-copies-replaced"
  property "the exact form agrees with the copies it replaced" do
    check all(attrs <- attrs(), name <- name()) do
      assert Html.attribute(attrs, name) == exact_reference(attrs, name)
    end
  end

  @tag subject: "LagrangeSite.Html.attribute/3"
  property "the case-insensitive form agrees with nav.ex's copy" do
    check all(attrs <- attrs(), name <- map(name(), &String.downcase/1)) do
      assert Html.attribute(attrs, name, :case_insensitive) ==
               case_insensitive_reference(attrs, name)
    end
  end

  @tag subject: "LagrangeSite.Html.attribute/2/two-forms-differ-exactly-case"
  test "the two forms differ exactly on case" do
    attrs = [{"HREF", "/a"}, {"href", "/b"}]

    assert Html.attribute(attrs, "href") == "/b"
    assert Html.attribute(attrs, "href", :case_insensitive) == "/a"
  end
end
