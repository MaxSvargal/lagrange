defmodule Axonn.ModelAccess.Cli.References do
  @moduledoc """
  The files a run's brief carried, as content blocks on the launch's first
  user message (`studio/FR-028`): images as image blocks, PDFs as document
  blocks, text as text blocks. A file that cannot be read is named in a text
  block rather than dropped, so the model knows it was attached.
  """
  require Logger

  @images ~w(image/png image/jpeg image/gif image/webp)

  @doc """
  Pops `:reference_attachments` (`{tenant_id, summaries}`) from `opts` and puts
  the blocks they resolve to under `:references`. A resumed session already
  holds them, so it gets none.
  """
  @spec put(keyword()) :: keyword()
  def put(opts) do
    case Keyword.pop(opts, :reference_attachments) do
      {{tenant_id, [_ | _] = attachments}, opts} ->
        if Keyword.get(opts, :resume_session_id),
          do: opts,
          else: with_blocks(opts, Enum.flat_map(attachments, &block(&1, tenant_id)))

      {_none, opts} ->
        opts
    end
  end

  defp with_blocks(opts, []), do: opts
  defp with_blocks(opts, blocks), do: Keyword.put(opts, :references, blocks)

  defp block(%{"id" => id} = attachment, tenant_id) do
    name = attachment["filename"] || id

    with {:ok, %{state: :stored} = asset} <-
           Axonn.Assets.get_asset(id,
             authorize?: false,
             tenant: tenant_id,
             not_found_error?: false
           ),
         {:ok, %{body: bytes}} <- Axonn.Assets.read_asset(asset) do
      content(asset.media_type, asset.filename || name, bytes)
    else
      other ->
        Logger.warning("references: attachment #{id} unread: #{inspect(other)}")
        [text("The person attached #{name}, but it could not be read.")]
    end
  rescue
    error ->
      Logger.warning("references: attachment #{id} unread: #{Exception.message(error)}")
      [text("The person attached #{attachment["filename"] || id}, but it could not be read.")]
  end

  defp block(_attachment, _tenant_id), do: []

  @doc "One attached file as content blocks: a caption, then the file."
  @spec content(String.t(), String.t(), binary()) :: [map()]
  def content(media_type, name, bytes) when media_type in @images,
    do: [text("Attached image: #{name}"), source("image", media_type, bytes)]

  def content("application/pdf", name, bytes),
    do: [text("Attached PDF: #{name}"), source("document", "application/pdf", bytes)]

  def content("text/" <> _, name, bytes),
    do: [text("Attached text file #{name}:\n\n" <> bytes)]

  def content(media_type, name, _bytes),
    do: [text("The person attached #{name} (#{media_type}), a kind the model cannot read.")]

  defp text(text), do: %{"type" => "text", "text" => text}

  defp source(type, media_type, bytes),
    do: %{
      "type" => type,
      "source" => %{
        "type" => "base64",
        "media_type" => media_type,
        "data" => Base.encode64(bytes)
      }
    }
end
