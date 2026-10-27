defmodule LagrangeAdminWeb.AgentWriterTest do
  @moduledoc """
  `LagrangeAdminWeb.AgentWriter` (`admin-console/FR-023`): an operator without
  `configures_agents?` has a write refused with the page's words and the
  page's handler never runs; `cancel`, and every event for a writer, reach it.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  defmodule Page do
    use Phoenix.LiveView

    on_mount {__MODULE__, :operator}
    on_mount {LagrangeAdminWeb.AgentWriter, :guard}

    def on_mount(:operator, _params, %{"writer" => writer?, "test" => test}, socket),
      do:
        {:cont,
         assign(socket,
           current_user: %{configures_agents?: writer?},
           test: :erlang.binary_to_term(test)
         )}

    def mount(_params, _session, socket), do: {:ok, socket}

    def handle_event(event, _params, socket) do
      send(socket.assigns.test, {:handled, event})
      {:noreply, socket}
    end

    def render(assigns) do
      ~H"""
      <p id="writer">{@writer?}</p>
      <p id="refusal">{Phoenix.Flash.get(@flash, :error)}</p>
      <button id="publish" phx-click="publish">Publish</button>
      <button id="preview" phx-click="preview">Preview</button>
      <button id="cancel" phx-click="cancel">Cancel</button>
      """
    end
  end

  defmodule PublishOnly do
    use Phoenix.LiveView

    on_mount {Page, :operator}

    on_mount {LagrangeAdminWeb.AgentWriter,
              {:guard, only: ~w(publish), refusal: "Only a writer may publish a prompt."}}

    defdelegate mount(params, session, socket), to: Page
    defdelegate handle_event(event, params, socket), to: Page
    defdelegate render(assigns), to: Page
  end

  defp open(conn, module, writer?) do
    session = %{"writer" => writer?, "test" => :erlang.term_to_binary(self())}
    {:ok, view, _html} = live_isolated(conn, module, session: session)
    view
  end

  @tag subject: "LagrangeAdminWeb.AgentWriter/a-non-writer-s-write-is-refused"
  test "a non-writer's write is refused with the flash and never handled", %{conn: conn} do
    view = open(conn, Page, false)
    assert view |> element("#writer") |> render() =~ "false"

    view |> element("#publish") |> render_click()

    assert view |> element("#refusal") |> render() =~
             "Only an operator who configures agents may change them."

    refute_received {:handled, "publish"}
  end

  @tag subject: "LagrangeAdminWeb.AgentWriter/a-non-writer-s-cancel-reaches-the"
  test "a non-writer's cancel reaches the page", %{conn: conn} do
    view = open(conn, Page, false)
    view |> element("#cancel") |> render_click()
    assert_received {:handled, "cancel"}
  end

  @tag subject: "LagrangeAdminWeb.AgentWriter/a-writer-s-write-reaches-the-page"
  test "a writer's write reaches the page", %{conn: conn} do
    view = open(conn, Page, true)
    view |> element("#publish") |> render_click()
    assert_received {:handled, "publish"}
    refute view |> element("#refusal") |> render() =~ "Only"
  end

  @tag subject: "LagrangeAdminWeb.AgentWriter/with-only-just-the-named-events-are"
  test "with only:, just the named events are refused, in the page's words", %{conn: conn} do
    view = open(conn, PublishOnly, false)

    view |> element("#preview") |> render_click()
    assert_received {:handled, "preview"}

    view |> element("#publish") |> render_click()
    assert view |> element("#refusal") |> render() =~ "Only a writer may publish a prompt."
    refute_received {:handled, "publish"}
  end
end
