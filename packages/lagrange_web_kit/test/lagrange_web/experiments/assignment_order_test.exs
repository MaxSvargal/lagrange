defmodule LagrangeWeb.Experiments.AssignmentOrderTest do
  @moduledoc "The variant comes from the query, then the conclusion, then the stored assignment, then the bucket (`web-shell/FR-1951`)."
  use ExUnit.Case, async: true
  use ExUnitProperties

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Plug.Conn
  import Plug.Test

  alias LagrangeWeb.Experiments
  alias LagrangeWeb.Experiments.Bucket

  defmodule Front do
    use LagrangeWeb.Experiments.Declaration,
      key: :front,
      variants: [a: 3400, b: 3300, c: 3300],
      control: :a
  end

  @secret String.duplicate("k", 64)

  defp source,
    do: StreamData.one_of([StreamData.constant(nil), StreamData.member_of([:a, :b, :c])])

  @tag scenario: "web-shell/FR-1951/S1"
  property "the first present source wins and only query and conclusion are forced" do
    check all(
            query <- source(),
            conclusion <- source(),
            stored <- source(),
            visitor <- StreamData.string(:alphanumeric, min_length: 1)
          ) do
      conclusions = if conclusion, do: [{"front", "#{conclusion}"}], else: []

      with_config(:lagrange_web_kit, [
        {LagrangeWeb.Experiments, [declarations: [Front], conclusions: conclusions]}
      ])

      entries = if stored, do: %{front: {stored, 1, false, []}}, else: %{}

      previous =
        %{conn(:get, "/") | secret_key_base: @secret}
        |> put_resp_cookie("_lg_xp", %{v: visitor, a: entries}, sign: true)

      path = if query, do: "/?ab_front=#{query}", else: "/"

      {conn, variant} =
        %{recycle_cookies(conn(:get, path), previous) | secret_key_base: @secret}
        |> Experiments.Plug.call([])
        |> Experiments.variant(:front)

      {expected, forced} =
        cond do
          query -> {query, true}
          conclusion -> {conclusion, true}
          stored -> {stored, false}
          true -> {Bucket.variant(:front, 1, visitor, Front.experiment().variants), false}
        end

      assert variant == expected
      assert Experiments.assignments(conn).front == %{variant: expected, forced: forced}
    end
  end
end
