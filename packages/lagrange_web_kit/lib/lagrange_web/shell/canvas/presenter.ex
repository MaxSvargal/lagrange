defmodule LagrangeWeb.Shell.Canvas.Presenter do
  @moduledoc """
  The canvas's geometry: where a column and row sit, what the address's
  `viewport` means, and which items are close enough to mount a live frame.
  Pure and socket-free.

  The viewport is an optional address parameter:

      /workspace/studio?project=<uuid>&conversation=<uuid>&viewport=<x>,<y>,<zoom>

  An absent or unparseable `viewport` computes the default fit; it never
  refuses. What is placed where is the product's.
  """
  @moduledoc tier: :public

  # One page's box: a browser window at the smallest viewport designers target.
  # Design pages and previews share it so variants compare side by side.
  @item_width 1366
  @default_width 1280
  @width_range 320..2560
  @item_height 768

  @item_gap 64

  # What `default_viewport/2` fits into before the client reports its size.
  @nominal_width 1280
  @nominal_height 800

  # 32 windows: guards against a broken height chain reporting unbounded height.
  @max_document_height @item_height * 32

  @min_zoom 0.1
  @max_zoom 4.0

  @typedoc "One unit on the canvas: an id and its box; the product's items carry more."
  @type item :: %{
          required(:id) => String.t(),
          required(:position) => %{x: number(), y: number(), width: number(), height: number()},
          optional(atom()) => term()
        }

  @typedoc "Pan position and zoom, as the address carries them."
  @type viewport :: %{x: float(), y: float(), zoom: float()}

  @doc "How far outside the viewport an item still mounts a live frame."
  @spec mount_margin() :: float()
  def mount_margin, do: 1.0

  @doc "The width every frame is drawn at until a builder picks another."
  @spec default_width() :: pos_integer()
  def default_width, do: @default_width

  @doc "The canvas width an address names; anything out of range is the default."
  @spec parse_width(term()) :: pos_integer()
  def parse_width(param) when is_binary(param) do
    case Integer.parse(param) do
      {width, ""} when width in @width_range -> width
      _other -> @default_width
    end
  end

  def parse_width(_param), do: @default_width

  @doc "The address parameters for `width`: none for the default."
  @spec encode_width(pos_integer()) :: keyword()
  def encode_width(@default_width), do: []
  def encode_width(width), do: [width: Integer.to_string(width)]

  @doc """
  `items` at `width`, each kept in its column, so frames close up at a
  narrower width and never overlap at a wider one.
  """
  @spec layout([item()], pos_integer()) :: [item()]
  def layout(items, width) do
    Enum.map(items, fn %{position: position} = item ->
      column = round(position.x / (position.width + @item_gap))
      %{item | position: %{position | x: column * (width + @item_gap), width: width}}
    end)
  end

  @doc "The zoom range the address is clamped into."
  @spec zoom_bounds() :: {float(), float()}
  def zoom_bounds, do: {@min_zoom, @max_zoom}

  @doc """
  One browser window's height on the canvas: an item's height in "Fit to
  window", and the floor a reported height is clamped to.

  The frame runtime holds a design's viewport at this height while expanded,
  so a `100vh` hero cannot grow the card in a loop.
  """
  @spec window_height() :: pos_integer()
  def window_height, do: @item_height

  @doc "The ceiling a reported document height is clamped to. See `@max_document_height`."
  @spec max_document_height() :: pos_integer()
  def max_document_height, do: @max_document_height

  @doc "The viewport size assumed until the client reports its own."
  @spec nominal_viewport_size() :: %{width: pos_integer(), height: pos_integer()}
  def nominal_viewport_size, do: %{width: @nominal_width, height: @nominal_height}

  @doc "One item's box, by column and row."
  @spec box(non_neg_integer(), non_neg_integer()) :: %{
          x: number(),
          y: number(),
          width: number(),
          height: number()
        }
  def box(column, row) do
    %{
      x: column * (@item_width + @item_gap),
      y: row * (@item_height + @item_gap),
      width: @item_width,
      height: @item_height
    }
  end

  @doc """
  The viewport an address carries, or the default fit when it is absent or
  unparseable.
  """
  @spec parse_viewport(String.t() | nil, [item()], %{width: number(), height: number()}) ::
          viewport()
  def parse_viewport(encoded, items, size \\ nominal_viewport_size())

  def parse_viewport(nil, items, size), do: default_viewport(items, size)

  def parse_viewport(encoded, items, size) when is_binary(encoded) do
    with [x, y, zoom] <- String.split(encoded, ",", parts: 3),
         {:ok, x} <- to_float(x),
         {:ok, y} <- to_float(y),
         {:ok, zoom} <- to_float(zoom) do
      %{x: x, y: y, zoom: clamp_zoom(zoom)}
    else
      _unparseable -> default_viewport(items, size)
    end
  end

  def parse_viewport(_other, items, size), do: default_viewport(items, size)

  @doc "The address encoding of a viewport (`<x>,<y>,<zoom>`)."
  @spec encode_viewport(viewport()) :: String.t()
  def encode_viewport(%{x: x, y: y, zoom: zoom}) do
    Enum.map_join([x, y, clamp_zoom(zoom)], ",", &trim_float/1)
  end

  @doc """
  The default fit: the placed items' own bounding box, brought to the top-left
  of a canvas `size` big, at a zoom that fits its width and one window of its
  height.

  `size` is the canvas the browser measured, or the nominal one before it has
  reported. The height bound is one window plus a gap either side, so a card
  in "Fit to window" shows whole with room for its header.

  A size's `inset` is the width a floating panel covers at its left edge; the
  fit fills the rest.

  With nothing placed, the canvas origin at 1:1.
  """
  @spec default_viewport([item()], %{
          required(:width) => number(),
          required(:height) => number(),
          optional(:inset) => number()
        }) :: viewport()
  def default_viewport(items, size \\ nominal_viewport_size())

  def default_viewport([], _size), do: %{x: 0.0, y: 0.0, zoom: 1.0}

  def default_viewport(items, %{width: canvas_width, height: canvas_height} = size) do
    inset = size |> Map.get(:inset, 0) |> min(canvas_width / 2)
    left = items |> Enum.map(& &1.position.x) |> Enum.min()
    top = items |> Enum.map(& &1.position.y) |> Enum.min()
    right = items |> Enum.map(&(&1.position.x + &1.position.width)) |> Enum.max()

    width = max(right - left, 1)

    zoom =
      Enum.min([
        1.0,
        (canvas_width - inset) / (width + @item_gap * 2),
        canvas_height / (@item_height + @item_gap * 2)
      ])
      |> clamp_zoom()
      |> Kernel.*(1.0)
      |> Float.floor(4)
      |> max(@min_zoom)

    # At the address's precision so the fit round-trips unchanged. Zoom rounds
    # down so the fit never comes out wider than the region it fills.
    %{
      x: address_precision(left - @item_gap - inset / zoom),
      y: address_precision(top - @item_gap),
      zoom: zoom
    }
  end

  @doc """
  Whether `item`'s frame is mounted at this viewport: true inside it and
  within `mount_margin/0` viewports around it, so items do not pop in.
  """
  @spec in_range?(item(), viewport(), %{width: number(), height: number()}) :: boolean()
  def in_range?(%{position: position}, %{x: x, y: y, zoom: zoom}, %{width: w, height: h}) do
    visible_w = w / max(zoom, @min_zoom)
    visible_h = h / max(zoom, @min_zoom)
    margin_w = visible_w * mount_margin()
    margin_h = visible_h * mount_margin()

    left = x - margin_w
    top = y - margin_h
    right = x + visible_w + margin_w
    bottom = y + visible_h + margin_h

    position.x < right and position.x + position.width > left and
      position.y < bottom and position.y + position.height > top
  end

  defp to_float(binary) do
    case Float.parse(String.trim(binary)) do
      {value, ""} -> {:ok, value}
      _otherwise -> :error
    end
  end

  defp clamp_zoom(zoom), do: zoom |> max(@min_zoom) |> min(@max_zoom)

  defp address_precision(value), do: Float.round(value * 1.0, 4)

  # `1.0` not `1.0e0`, `0.5` not `0.5000000000000001`: a round-trip must come
  # back character-identical.
  defp trim_float(value) do
    value
    |> Float.round(4)
    |> :erlang.float_to_binary([:compact, decimals: 4])
  end
end
