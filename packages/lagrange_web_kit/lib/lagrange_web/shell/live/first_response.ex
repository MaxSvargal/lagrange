defmodule LagrangeWeb.Shell.Live.FirstResponse do
  @moduledoc """
  the first response is the frame, the regions the live page
  fills, drawn loading, with nothing read, subscribed or watched for it.
  """
  @moduledoc tier: :public
  import Phoenix.Component, only: [assign: 3]

  alias Phoenix.LiveView.AsyncResult

  def init(socket) do
    socket
    |> assign(:studio_content, AsyncResult.loading())
    |> assign(:projects, [])
    |> assign(:project, nil)
    |> assign(:frame_project_id, nil)
    |> assign(:arrangement, :landing)
    |> assign(:selected_conversation_id, nil)
    |> assign(:create_conversation_form, nil)
    |> assign(:create_conversation_error, nil)
    |> assign(:rename_conversation_form, nil)
  end

  def from_params(socket, params) do
    arrangement = if Map.has_key?(params, "project"), do: :project, else: :landing

    socket
    |> assign(:arrangement, arrangement)
    |> assign(:frame_project_id, params["project"])
  end
end
