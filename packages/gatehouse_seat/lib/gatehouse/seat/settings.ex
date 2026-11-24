defmodule Gatehouse.Seat.Settings do
  @moduledoc """
  The seat's settings (`gates/FR-058`): the `seat` object of
  `<git common dir>/gatehouse/config.json`, and its `rungs` map of rung to
  kind. Outside a repository, or without the file, the defaults.
  """

  @keys Map.new(
          ~w(cpus memory_gb default_memory_gb starve_after_s port shares light_shares retry_ms state)a,
          &{Atom.to_string(&1), &1}
        )

  @doc "The seat options and the rung kinds of the repository at `cwd`."
  @spec read(Path.t()) :: {keyword(), %{String.t() => String.t()}}
  def read(cwd \\ File.cwd!()) do
    seat =
      with {dir, 0} <-
             System.cmd("git", ["rev-parse", "--path-format=absolute", "--git-common-dir"],
               cd: cwd,
               stderr_to_stdout: true
             ),
           {:ok, text} <- File.read(Path.join([String.trim(dir), "gatehouse", "config.json"])),
           {:ok, %{"seat" => %{} = seat}} <- JSON.decode(text) do
        seat
      else
        _ -> %{}
      end

    settings = for {key, value} <- seat, Map.has_key?(@keys, key), do: {@keys[key], value}
    {settings, Map.get(seat, "rungs", %{})}
  end
end
