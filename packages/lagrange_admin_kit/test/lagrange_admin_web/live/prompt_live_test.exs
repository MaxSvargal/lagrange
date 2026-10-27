defmodule LagrangeAdminWeb.PromptLiveTest do
  @moduledoc "A prompt subject no declared preview claims (`admin-console/FR-059`)."
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  @tag criterion: "admin-console/FR-059"
  @tag subject: "LagrangeAdminWeb.PromptLive/a-subject-no-declared-preview-claims-renders"
  test "a subject no declared preview claims renders the editor with no preview and no error",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/agents/prompts/fragment.task.stands")
    render_async(view)

    assert has_element?(view, "#draft-form")
    refute has_element?(view, "#lane-sent")
    refute has_element?(view, "#lane-error")
  end
end
