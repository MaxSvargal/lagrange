defmodule LagrangeGen.Extensions do
  @moduledoc """
  What a generated application's Repo is written with to install
  `LagrangeApp.Extensions.postgres/0` (`sandbox/FR-247`).
  """
  @moduledoc tier: :public

  @postgres LagrangeApp.Extensions.postgres()

  @doc """
  The value of a generated Repo's `installed_extensions/0`. AshPostgres reads
  the six names at runtime to offer their functions; `snapshot/0` keeps
  `mix ash.codegen` from creating them other than through
  `LagrangeApp.Extensions.Migration`.
  """
  @spec installed() :: [String.t() | module()]
  def installed, do: ["ash-functions", LagrangeApp.Extensions.Migration | @postgres]

  @doc "Where a generated Repo's extension snapshot lives."
  @spec snapshot_path() :: String.t()
  def snapshot_path, do: "priv/resource_snapshots/repo/extensions.json"

  @doc "The extension snapshot that records the six as created by the migration."
  @spec snapshot() :: String.t()
  def snapshot do
    names = Enum.map_join(@postgres, ",\n    ", &~s("#{&1}"))
    "{\n  \"installed\": [\n    #{names}\n  ]\n}\n"
  end

  @doc "The extension callback of a generated Repo, indented for its module body."
  @spec repo_callbacks() :: String.t()
  def repo_callbacks do
    callback =
      "def installed_extensions, do: #{inspect(installed())}"
      |> Code.format_string!()
      |> IO.iodata_to_binary()
      |> String.replace("\n", "\n  ")

    "  @impl true\n  #{callback}\n"
  end
end
