defmodule Lagrange.Engine.RunArchive.Lines do
  @moduledoc """
  A collectable that inflates a gzipped JSON-lines body chunk by chunk and
  decodes each line, so a run archive is read without holding its compressed
  bytes (`agents/FR-431`). Collects into `{:ok, rows}` or `{:error, reason}`.
  """
  @moduledoc tier: :internal
  defstruct []

  @type t :: %__MODULE__{}

  @spec new() :: t()
  def new, do: %__MODULE__{}

  defimpl Collectable do
    def into(_lines) do
      z = :zlib.open()
      :ok = :zlib.inflateInit(z, 31)
      {%{z: z, rest: "", rows: [], error: nil}, &collect/2}
    end

    defp collect(%{error: nil} = acc, {:cont, chunk}) do
      acc.z |> :zlib.inflate(chunk) |> IO.iodata_to_binary() |> then(&parse(acc, acc.rest <> &1))
    rescue
      error in ErlangError -> %{acc | error: {:archive_unreadable, error}}
    end

    defp collect(acc, {:cont, _chunk}), do: acc

    defp collect(acc, :done) do
      result = finish(acc)
      :zlib.close(acc.z)
      result
    end

    defp collect(acc, :halt) do
      :zlib.close(acc.z)
      :ok
    end

    defp finish(%{error: nil} = acc) do
      :zlib.inflateEnd(acc.z)

      case parse(acc, acc.rest <> "\n") do
        %{error: nil, rows: rows} -> {:ok, Enum.reverse(rows)}
        %{error: error} -> {:error, error}
      end
    rescue
      error in ErlangError -> {:error, {:archive_unreadable, error}}
    end

    defp finish(%{error: error}), do: {:error, error}

    defp parse(acc, text) do
      {lines, [rest]} = text |> String.split("\n") |> Enum.split(-1)

      lines
      |> Enum.reject(&(&1 == ""))
      |> Enum.reduce_while(%{acc | rest: rest}, fn line, acc ->
        case Jason.decode(line) do
          {:ok, row} -> {:cont, %{acc | rows: [row | acc.rows]}}
          {:error, error} -> {:halt, %{acc | error: error}}
        end
      end)
    end
  end
end
