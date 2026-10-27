defmodule Lagrange.Promoted.ServeAssetsAndWebhooksFromTheFramework.SwimlanesTest.Section do
  @moduledoc false
  use Phoenix.Component
  @behaviour LagrangeAdminWeb.RunSection

  @impl LagrangeAdminWeb.RunSection
  def load(_run, _actor) do
    {:ok,
     %{
       timeline: %{
         span: 600,
         lanes: [
           %{
             id: "render",
             kind: :stage,
             label: "render",
             from: 0,
             to: 200,
             walls: [],
             stage_id: nil
           },
           %{
             id: "voice",
             kind: :design_lane,
             label: "voice",
             from: 100,
             to: 400,
             walls: [%{code: "lane_wall_clock_ceiling", at: 400}],
             stage_id: nil
           }
         ],
         pauses: [
           %{
             id: "gate-1",
             kind: :approval,
             waited_on: "approval",
             from: 400,
             to: 600,
             seconds: 200,
             open?: false
           }
         ]
       }
     }}
  end

  @impl LagrangeAdminWeb.RunSection
  def render(assigns) do
    ~H"""
    <LagrangeAdminWeb.Swimlanes.swimlanes timeline={@timeline} run_id={@run.id} />
    """
  end
end

defmodule Lagrange.Promoted.ServeAssetsAndWebhooksFromTheFramework.SwimlanesTest do
  @moduledoc """
  Promoted out of the archived change serve-assets-and-webhooks-from-the-framework.

  `admin-console/FR-060`: a second product's run section draws swimlanes from the platform admin.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Promoted.ServeAssetsAndWebhooksFromTheFramework.SwimlanesTest.Section

  @tag scenario: "admin-console/FR-060/S1"
  test "a second product's run section draws swimlanes" do
    run = %{id: Ecto.UUID.generate()}

    %{html: {:safe, html}, failed?: false} =
      LagrangeAdminWeb.RunSection.draw(%{name: :second, module: Section}, run, nil)

    page = LazyHTML.from_fragment(html)

    lanes = LazyHTML.query(page, "#run-timeline svg > g[data-lane]")
    pauses = LazyHTML.query(page, "#run-timeline svg > g[data-pauses]")

    assert Enum.count(lanes) + Enum.count(pauses) == 3
    assert page |> LazyHTML.query("g[data-pauses] g[data-pause]") |> Enum.count() == 1

    assert page
           |> LazyHTML.query(~s(g[data-lane="voice"] g[data-wall="lane_wall_clock_ceiling"]))
           |> Enum.count() == 1

    assert page |> LazyHTML.query(~s(g[data-lane="render"] g[data-wall])) |> Enum.count() == 0
  end
end
