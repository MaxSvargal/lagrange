defmodule AxonnWeb.Shell.Live.PanesCallbackTest.NotAComponent do
  @moduledoc false
end

defmodule AxonnWeb.Shell.Live.PanesCallbackTest.ReviewAsk do
  @moduledoc false
  use Phoenix.Component

  def render(assigns), do: ~H"<p>review</p>"
end

defmodule AxonnWeb.Shell.Live.PanesCallbackTest.ShellLive do
  @moduledoc false
  use Phoenix.LiveView

  use AxonnWeb.Shell.Live,
    panes: [artifacts: %{}, asks: %{review: AxonnWeb.Shell.Live.PanesCallbackTest.ReviewAsk}]

  @impl Phoenix.LiveView
  def mount(_params, _session, socket), do: {:ok, socket}

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <div
      id="shell"
      data-registry={to_string(@panes == AxonnWeb.Shell.Panes.new!(panes()))}
      data-review={inspect(AxonnWeb.Shell.Panes.ask(@panes, :review))}
    >
    </div>
    """
  end
end

defmodule AxonnWeb.Shell.Live.PanesCallbackTest do
  # Sync: compiles_modules -- it compiles views into the node-wide code server.
  use ExUnit.Case, async: false

  import Phoenix.ConnTest, only: [build_conn: 0]
  import Phoenix.LiveViewTest

  alias AxonnWeb.Shell.Live.PanesCallbackTest.{NotAComponent, ReviewAsk, ShellLive}

  @endpoint AxonnWebKit.TestEndpoint

  defp compile_error(source) do
    Code.compile_quoted(source)
    nil
  rescue
    error -> Exception.message(error)
  end

  @tag scenario: "web-shell/FR-405/S1"
  test "a view whose panes/0 names a module with no render/1 does not compile" do
    message =
      compile_error(
        quote do
          defmodule AxonnWeb.Shell.Live.PanesCallbackTest.BadLive do
            use Phoenix.LiveView
            use AxonnWeb.Shell.Live

            @impl AxonnWeb.Shell.Live
            def panes, do: [asks: %{review: AxonnWeb.Shell.Live.PanesCallbackTest.NotAComponent}]
          end
        end
      )

    assert is_binary(message), "the live view compiled"
    assert message =~ inspect(NotAComponent)
    assert message =~ ":review"
  end

  @tag scenario: "web-shell/FR-405/S2"
  test "a shell view's panes assign is the registry its panes/0 builds" do
    {:ok, view, _html} = live_isolated(build_conn(), ShellLive)

    assert has_element?(view, "#shell[data-registry='true']")
    assert has_element?(view, ~s(#shell[data-review="#{inspect(ReviewAsk)}"]))
  end
end
