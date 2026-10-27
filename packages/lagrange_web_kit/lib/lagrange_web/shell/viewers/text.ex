defmodule LagrangeWeb.Shell.Viewers.Text do
  @moduledoc "The plain-text and Markdown viewers (`web-shell/FR-408`); raw HTML is escaped, never run."
  @moduledoc tier: :internal
  use Phoenix.Component

  import LagrangeWeb.Shell.Viewers.Unreadable, only: [unreadable: 1]

  @extension [strikethrough: true, table: true, autolink: true, tasklist: true]
  @markdown [extension: @extension, render: [escape: true, hardbreaks: true]]

  attr :artifact, :map, required: true

  def plain(%{artifact: %{text: text}} = assigns) when is_binary(text) do
    ~H"""
    <pre
      data-part="artifact"
      data-type={@artifact.type}
      data-artifact={@artifact.id}
      class="whitespace-pre-wrap break-words"
    >{@artifact.text}</pre>
    """
  end

  def plain(assigns), do: unreadable(assigns)

  attr :artifact, :map, required: true

  def markdown(%{artifact: %{text: text}} = assigns) when is_binary(text) do
    assigns = assign(assigns, :html, html(text))

    ~H"""
    <div data-part="artifact" data-type={@artifact.type} data-artifact={@artifact.id}>{@html}</div>
    """
  end

  def markdown(assigns), do: unreadable(assigns)

  defp html(text) do
    case MDEx.to_html(text, @markdown) do
      {:ok, html} -> Phoenix.HTML.raw(html)
      {:error, _reason} -> text
    end
  end
end
