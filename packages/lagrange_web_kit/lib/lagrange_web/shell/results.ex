defmodule LagrangeWeb.Shell.Results do
  @moduledoc """
  A completed run's results page (`studio/FR-413`): the deliverables grouped by
  map item and variant, each with its viewer, file name, size and download,
  "Download all" when there is more than one, and the items that failed with
  their reasons. `path/1` is the address the completion notification links.
  """
  @moduledoc tier: :internal
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  alias LagrangeWeb.Shell.Artifact
  alias LagrangeWeb.Shell.Panes

  attr :run_id, :string, required: true

  attr :groups, :list,
    required: true,
    doc: "`%{key, label, deliverables: [%{artifact, filename, byte_size, download}]}`"

  attr :failed, :list, default: [], doc: "`%{key, label, reason}`"
  attr :panes, Panes, default: %Panes{}

  def results(assigns) do
    assigns =
      assign(assigns, :count, Enum.sum(for g <- assigns.groups, do: length(g.deliverables)))

    ~H"""
    <section data-part="results" data-run={@run_id} class="flex flex-col gap-ax-150">
      <a
        :if={@count > 1}
        href={"/workspace/runs/#{@run_id}/deliverables.zip"}
        data-part="download-all"
        class="self-start"
      >
        {dgettext("vocabulary", "Download all")}
      </a>
      <section
        :for={group <- @groups}
        data-part="result-group"
        data-group={group.key}
        class="flex flex-col gap-ax-100"
      >
        <h3>{group.label}</h3>
        <div class="grid grid-cols-[repeat(auto-fit,minmax(min(100%,16rem),1fr))] gap-ax-100">
          <figure
            :for={item <- group.deliverables}
            data-part="deliverable"
            class="flex flex-col gap-ax-050"
          >
            <Artifact.artifact artifact={item.artifact} panes={@panes} />
            <figcaption class="flex flex-wrap items-center justify-between gap-ax-050">
              <span class="break-all">{item.filename}</span>
              <span class="text-muted-foreground">{size(item.byte_size)}</span>
              <a href={item.download} download data-part="download">
                {dgettext("vocabulary", "Download")}
              </a>
            </figcaption>
          </figure>
        </div>
      </section>
      <ul :if={@failed != []} data-part="failed-items">
        <li :for={item <- @failed} data-part="failed-item" data-group={item.key}>
          {item.label}: {item.reason}
        </li>
      </ul>
    </section>
    """
  end

  @doc "The results page of a run, the address a completion notification links."
  @spec path(String.t()) :: String.t()
  def path(run_id), do: "/workspace/studio?run=#{run_id}&view=results"

  defp size(nil), do: ""
  defp size(bytes) when bytes < 1024, do: "#{bytes} B"
  defp size(bytes) when bytes < 1_048_576, do: "#{Float.round(bytes / 1024, 1)} KB"
  defp size(bytes) when bytes < 1_073_741_824, do: "#{Float.round(bytes / 1_048_576, 1)} MB"
  defp size(bytes), do: "#{Float.round(bytes / 1_073_741_824, 1)} GB"
end
