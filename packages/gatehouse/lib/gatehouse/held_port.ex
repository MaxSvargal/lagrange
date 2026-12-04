defmodule Gatehouse.HeldPort do
  @moduledoc """
  The loopback port a gate gives a container it starts (`testing/FR-1614`):
  taken from the kernel by binding port 0 and held by that socket until the
  container's start returns, so no other pick of the machine gets it
  meanwhile. A start refused with "address already in use" runs again on a
  new port, at most three tries, each refusal handed to `record:`.
  """
  @moduledoc tier: :internal

  @tries 3

  @type row :: %{String.t() => term()}

  @doc """
  Runs `start` with a held port and returns its `{output, status}`.
  `take:` gives `{port, release}` (default `take/0`), `record:` gets one
  `port_bind` row per refused try.
  """
  @spec run((pos_integer() -> {String.t(), integer()}), keyword()) :: {String.t(), integer()}
  def run(start, opts \\ []) do
    attempt(start, Keyword.get(opts, :take, &take/0), opts[:record] || fn _ -> :ok end, 1)
  end

  defp attempt(start, take, record, n) do
    {port, release} = take.()

    result =
      try do
        start.(port)
      after
        release.()
      end

    case result do
      {output, status} when status != 0 and n < @tries ->
        if output =~ ~r/address already in use/i do
          record.(%{
            "class" => "port_bind",
            "port" => port,
            "attempt" => n,
            "line" => line(output)
          })

          attempt(start, take, record, n + 1)
        else
          result
        end

      _ ->
        result
    end
  end

  defp line(output) do
    output
    |> String.split("\n", trim: true)
    |> Enum.find("", &(&1 =~ ~r/address already in use/i))
    |> String.slice(0, 200)
  end

  @doc """
  A free loopback port and the function that lets it go. On Linux the bound
  socket (address reuse on, never listening) is held until the release, so
  a container engine that binds with address reuse still gets the port; on
  other systems it is let go at once and the retry covers the race.
  """
  @spec take() :: {pos_integer(), (-> :ok)}
  def take do
    {:ok, socket} = :socket.open(:inet, :stream, :tcp)
    :ok = :socket.setopt(socket, {:socket, :reuseaddr}, true)
    :ok = :socket.bind(socket, %{family: :inet, addr: {127, 0, 0, 1}, port: 0})
    {:ok, %{port: port}} = :socket.sockname(socket)
    release = fn -> :socket.close(socket) end

    if :os.type() == {:unix, :linux} do
      {port, release}
    else
      release.()
      {port, fn -> :ok end}
    end
  end
end
