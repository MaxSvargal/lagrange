defmodule LagrangeWeb.ValidatorTest do
  @moduledoc """
  `assets/FR-010`, `design/FR-311`: `LagrangeWeb.Validator.fresh?/2` holds
  exactly when `if-none-match` lists the response's tag, strong or weak, in
  any position.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias LagrangeWeb.Validator

  defp tag, do: map(string(:alphanumeric, min_length: 1, max_length: 12), &~s("#{&1}"))

  defp conn_with(headers) do
    Enum.reduce(headers, Plug.Test.conn(:get, "/"), fn value, conn ->
      %{conn | req_headers: conn.req_headers ++ [{"if-none-match", value}]}
    end)
  end

  defp render(tags, weak?) do
    Enum.map_join(tags, ", ", fn t -> if weak?, do: "W/" <> t, else: t end)
  end

  @tag subject: "LagrangeWeb.Validator/fresh-exactly-etag-listed"
  property "fresh exactly when the etag is listed" do
    check all(
            etag <- tag(),
            others <- list_of(tag(), max_length: 4),
            listed? <- boolean(),
            weak? <- boolean(),
            position <- integer(0..4),
            split? <- boolean()
          ) do
      others = Enum.reject(others, &(&1 == etag))
      tags = if listed?, do: List.insert_at(others, position, etag), else: others

      headers =
        cond do
          tags == [] -> []
          split? -> Enum.map(tags, &render([&1], weak?))
          true -> [render(tags, weak?)]
        end

      assert Validator.fresh?(conn_with(headers), etag) == listed?
    end
  end

  @tag subject: "LagrangeWeb.Validator/not-match"
  test "* is not a match" do
    refute Validator.fresh?(conn_with(["*"]), ~s("abc"))
  end

  @tag subject: "LagrangeWeb.Validator/unquoted-value-not-match-quoted"
  test "an unquoted value does not match a quoted tag" do
    refute Validator.fresh?(conn_with(["abc"]), ~s("abc"))
  end
end
