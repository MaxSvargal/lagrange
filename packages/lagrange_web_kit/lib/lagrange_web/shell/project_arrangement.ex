defmodule LagrangeWeb.Shell.ProjectArrangement do
  @moduledoc """
  The project arrangement's workspace: the region the canvas fills, with no
  inset around it. The conversation sits in the rail, not here.
  """
  @moduledoc tier: :extension
  use Phoenix.Component

  attr :project_id, :string, required: true, doc: "The open project's id."
  slot :inner_block, required: true, doc: "The canvas."

  def project_arrangement(assigns) do
    ~H"""
    <div
      id="studio-project"
      data-part="project-arrangement"
      data-project-id={@project_id}
      class="flex h-full min-h-0 flex-col"
    >
      <div class="relative flex min-h-0 flex-1">
        <section
          id="studio-workspace"
          data-part="workspace"
          class="relative flex min-h-0 min-w-0 flex-1"
        >
          {render_slot(@inner_block)}
        </section>
      </div>
    </div>
    """
  end
end
