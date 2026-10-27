defmodule LagrangeWebKit.Download.Zip do
  @moduledoc """
  A streaming ZIP writer (`assets/FR-019`): STORE entries, a data descriptor
  after each and Zip64 throughout, so no size is needed up front and the CRC
  is computed as bytes pass. The state holds one record per finished entry,
  never the bytes.

      {head, zip} = Zip.entry_start(Zip.new(), "a.mp4")
      {body, zip} = Zip.entry_data(zip, bytes)
      {tail, zip} = Zip.entry_end(zip)
      Zip.finish(zip)
  """
  @moduledoc tier: :internal
  import Bitwise

  @zip64 0xFFFFFFFF
  @flags 0x0808
  @version 45

  defstruct offset: 0, open: nil, done: [], dos: nil

  @type t :: %__MODULE__{}

  @spec new(DateTime.t()) :: t()
  def new(now \\ DateTime.utc_now()), do: %__MODULE__{dos: dos(now)}

  @doc "The local header for `name`; `name` is written as UTF-8."
  @spec entry_start(t(), String.t()) :: {iodata(), t()}
  def entry_start(%__MODULE__{open: nil} = zip, name) do
    {time, date} = zip.dos

    header = [
      <<0x04034B50::little-32, @version::little-16, @flags::little-16, 0::little-16>>,
      <<time::little-16, date::little-16, 0::little-32, @zip64::little-32, @zip64::little-32>>,
      <<byte_size(name)::little-16, 20::little-16>>,
      name,
      <<1::little-16, 16::little-16, 0::little-64, 0::little-64>>
    ]

    open = %{name: name, offset: zip.offset, crc: 0, size: 0}
    {header, %{zip | open: open, offset: zip.offset + iodata_length(header)}}
  end

  @spec entry_data(t(), binary()) :: {iodata(), t()}
  def entry_data(%__MODULE__{open: open} = zip, data) do
    open = %{open | crc: :erlang.crc32(open.crc, data), size: open.size + byte_size(data)}
    {data, %{zip | open: open, offset: zip.offset + byte_size(data)}}
  end

  @doc "The data descriptor closing the open entry."
  @spec entry_end(t()) :: {iodata(), t()}
  def entry_end(%__MODULE__{open: open} = zip) do
    descriptor =
      <<0x08074B50::little-32, open.crc::little-32, open.size::little-64, open.size::little-64>>

    {descriptor,
     %{zip | open: nil, done: [open | zip.done], offset: zip.offset + byte_size(descriptor)}}
  end

  @doc "The central directory and the Zip64 end records."
  @spec finish(t()) :: iodata()
  def finish(%__MODULE__{open: nil} = zip) do
    {time, date} = zip.dos
    entries = Enum.reverse(zip.done)
    directory = Enum.map(entries, &central(&1, time, date))
    size = iodata_length(directory)
    count = length(entries)
    end64 = zip.offset + size

    [
      directory,
      <<0x06064B50::little-32, 44::little-64, @version::little-16, @version::little-16,
        0::little-32, 0::little-32, count::little-64, count::little-64, size::little-64,
        zip.offset::little-64>>,
      <<0x07064B50::little-32, 0::little-32, end64::little-64, 1::little-32>>,
      <<0x06054B50::little-32, 0::little-16, 0::little-16, 0xFFFF::little-16, 0xFFFF::little-16,
        @zip64::little-32, @zip64::little-32, 0::little-16>>
    ]
  end

  defp central(entry, time, date) do
    [
      <<0x02014B50::little-32, @version::little-16, @version::little-16, @flags::little-16,
        0::little-16, time::little-16, date::little-16, entry.crc::little-32, @zip64::little-32,
        @zip64::little-32, byte_size(entry.name)::little-16, 28::little-16, 0::little-16,
        0::little-16, 0::little-16, 0::little-32, @zip64::little-32>>,
      entry.name,
      <<1::little-16, 24::little-16, entry.size::little-64, entry.size::little-64,
        entry.offset::little-64>>
    ]
  end

  defp iodata_length(iodata), do: IO.iodata_length(iodata)

  defp dos(%DateTime{year: year} = now) when year >= 1980 do
    time = now.hour <<< 11 ||| now.minute <<< 5 ||| div(now.second, 2)
    date = (year - 1980) <<< 9 ||| now.month <<< 5 ||| now.day
    {time, date}
  end

  defp dos(_before_1980), do: {0, 0x21}
end
