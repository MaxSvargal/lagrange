defmodule AxonnWeb.Shell.PaneTest.ReviewPane do
  @moduledoc false
  use Phoenix.Component

  def render(assigns), do: ~H|<p data-part="review-pane">{@ask.label}</p>|
end

defmodule AxonnWeb.Shell.PaneTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias Axonn.Engine.Gate.Ask
  alias AxonnWeb.Shell.Gate
  alias AxonnWeb.Shell.Panes
  alias AxonnWeb.Shell.PaneTest.ReviewPane

  defp ask(kind) do
    %Ask{
      gate_id: Ecto.UUID.generate(),
      kind: kind,
      as: :buttons,
      label: "Waiting for you to review the draft",
      description: "",
      inputs: [],
      choices: [],
      actions: [
        %Ask.Action{
          name: :approve,
          label: "Publish it",
          style: :primary,
          effect: :resume,
          inputs: :all
        }
      ],
      render: nil
    }
  end

  defp draw(ask, panes),
    do: (&Gate.gate/1) |> render_component(ask: ask, panes: panes) |> LazyHTML.from_fragment()

  @tag scenario: "web-shell/FR-406/S1"
  test "a gate drawn by its kind's registered pane names that pane on its wrapper" do
    html = draw(ask(:review), Panes.new!(asks: %{review: ReviewPane}))

    assert html |> LazyHTML.query("[data-pane]") |> LazyHTML.attribute("data-pane") ==
             [inspect(ReviewPane)]

    assert html |> LazyHTML.query("[data-pane] [data-part='review-pane']") |> Enum.count() == 1
  end

  @tag scenario: "web-shell/FR-406/S2"
  test "two gates of a kind with no pane draw the generic view and log the kind once" do
    kind = :"unregistered_#{System.unique_integer([:positive])}"

    log =
      capture_log([level: :warning], fn ->
        for _gate <- 1..2 do
          html = draw(ask(kind), Panes.new!([]))
          assert html |> LazyHTML.query("[data-part='gate']") |> Enum.count() == 1
          assert html |> LazyHTML.query("[data-pane]") |> Enum.count() == 0
        end
      end)

    assert length(String.split(log, inspect(kind))) - 1 == 1, log
  end
end
