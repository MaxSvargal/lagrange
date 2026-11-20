defmodule Lagrange.ModelAccess.Cli.References do
  @moduledoc """
  The files a launch's message carried, as content blocks on its user message: images as image blocks, PDFs as document blocks, text as
  text blocks. A file that cannot be read, or does not fit the message's
  budget, or is empty, is named in a text block rather than dropped, so the
  model knows it was attached.
  """
  @moduledoc tier: :internal
  require Logger

  @images ~w(image/png image/jpeg image/gif image/webp)
  @image_bytes 5 * 1024 * 1024
  @pdf_bytes 20 * 1024 * 1024
  @text_bytes 200_000
  @budget_bytes 20 * 1024 * 1024

  @doc """
  Pops `:reference_attachments` (`{tenant_id, summaries}`) from `opts` and puts
  the blocks they resolve to under `:references`.
  """
  @spec put(keyword()) :: keyword()
  def put(opts) do
    case Keyword.pop(opts, :reference_attachments) do
      {{tenant_id, [_ | _] = attachments}, opts} ->
        {blocks, _left} =
          Enum.flat_map_reduce(attachments, @budget_bytes, &block(&1, tenant_id, &2))

        with_blocks(opts, blocks)

      {_none, opts} ->
        opts
    end
  end

  defp with_blocks(opts, []), do: opts
  defp with_blocks(opts, blocks), do: Keyword.put(opts, :references, blocks)

  defp block(%{"id" => id} = attachment, tenant_id, left) do
    name = attachment["filename"] || id

    with {:ok, %{state: :stored} = asset} <-
           Lagrange.Assets.get_asset(id,
             authorize?: false,
             tenant: tenant_id,
             not_found_error?: false
           ),
         :ok <- declared_fit(asset, left),
         {:ok, %{body: bytes}} <- Lagrange.Assets.read_asset(asset) do
      within(asset.media_type, asset.filename || name, bytes, left)
    else
      :too_large ->
        {[too_large(name)], left}

      other ->
        Logger.warning("references: attachment #{id} unread: #{inspect(other)}")
        {[text("The person attached #{name}, but it could not be read.")], left}
    end
  rescue
    error ->
      Logger.warning("references: attachment #{id} unread: #{Exception.message(error)}")
      name = attachment["filename"] || id
      {[text("The person attached #{name}, but it could not be read.")], left}
  end

  defp block(_attachment, _tenant_id, left), do: {[], left}

  defp declared_fit(%{media_type: media_type, byte_size: size}, left) when is_integer(size) do
    case cap(media_type) do
      nil -> :ok
      cap when size > min(cap, left) -> :too_large
      _fits -> :ok
    end
  end

  defp declared_fit(_asset, _left), do: :ok

  defp cap(media_type) when media_type in @images, do: @image_bytes
  defp cap("application/pdf"), do: @pdf_bytes
  defp cap(_media_type), do: nil

  @doc """
  One attached file as content blocks within `left` bytes of its message's
  budget, and the budget left after it. An image or PDF past its kind's cap or
  the budget is named as too large; a text file is cut to fit.
  """
  @spec within(String.t(), String.t(), binary(), non_neg_integer()) ::
          {[map()], non_neg_integer()}
  def within(_media_type, name, "", left),
    do: {[text("The person attached #{name}, but the file is empty.")], left}

  def within("text/" <> _ = media_type, name, bytes, left) do
    case prefix(bytes, min(@text_bytes, left)) do
      "" when bytes != "" ->
        {[too_large(name)], left}

      ^bytes ->
        {content(media_type, name, bytes), left - byte_size(bytes)}

      kept ->
        caption = "Attached text file #{name}, its first #{byte_size(kept)} bytes:\n\n"
        {[text(caption <> kept)], left - byte_size(kept)}
    end
  end

  def within(media_type, name, bytes, left) do
    case cap(media_type) do
      cap when is_integer(cap) and byte_size(bytes) > min(cap, left) -> {[too_large(name)], left}
      nil -> {content(media_type, name, bytes), left}
      _fits -> {content(media_type, name, bytes), left - byte_size(bytes)}
    end
  end

  defp prefix(bytes, max) when byte_size(bytes) <= max, do: bytes

  defp prefix(bytes, max) do
    case :unicode.characters_to_binary(binary_part(bytes, 0, max)) do
      {_incomplete_or_error, valid, _rest} -> valid
      valid -> valid
    end
  end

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

  defp too_large(name),
    do: text("The person attached #{name}, but it is too large to include.")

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
