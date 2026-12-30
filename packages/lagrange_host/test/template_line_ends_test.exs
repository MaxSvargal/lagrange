defmodule LagrangeHost.TemplateLineEndsTest do
  # protects: deployment/FR-2637 no template line runs into the next one: the template module drops the newline after a
  # block tag, so a line of text that ends in one needs an empty line after it
  use ExUnit.Case, async: true

  @tag scenario: "deployment/FR-2637/S4"
  test "a text line that ends in a block tag is followed by an empty line" do
    glued =
      for path <- Path.wildcard(Path.join(LagrangeHost.package_roles(), "*/templates/**/*.j2")),
          lines = path |> File.read!() |> outside_tags() |> String.split("\n"),
          {[line, next], n} <- lines |> Enum.chunk_every(2, 1, :discard) |> Enum.with_index(1),
          line =~ ~r/\S\s*%}$/ and text?(line) and next != "",
          do: "#{Path.relative_to(path, LagrangeHost.package_roles())}:#{n}"

    assert glued == []
  end

  # A tag over several lines becomes one line of the same height, a macro's body is no output.
  defp outside_tags(text) do
    text = Regex.replace(~r/{% macro .*?{% endmacro %}/s, text, &blank/1)
    Regex.replace(~r/{%(?:(?!%}).)*\n.*?%}/s, text, &blank/1)
  end

  defp blank(tag), do: String.replace(tag, ~r/[^\n]/, "")

  defp text?(line), do: Regex.replace(~r/{%.*?%}/, line, "") =~ ~r/\S/
end
