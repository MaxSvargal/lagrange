defmodule Gatehouse.OpenSpec.Archive do
  @moduledoc """
  Archives a change: `openspec archive CHANGE --yes`, then the archive
  index (`verification/FR-1291`) and, when `openspec: [lock:]` is set, the
  obligation lock rewritten from the living specs (`verification/FR-1301`).
  The deferred tasks of a change whose open tasks are all deferred move to
  their targets first (`verification/FR-10633`). Each contract test takes its
  promotion row and the archived `contract/` goes (`testing/FR-080`); one no
  live test grades refuses the archive. A refused archive writes nothing.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{ArchiveIndex, Later, ObligationLock, PromotedPointers, Tree}

  @doc """
  Archives `change` under `root`. `env:` adds variables to the `openspec`
  run; `validate: false` skips its validation; `promote: false` leaves the
  contract tests, for a tree without the suite; `records: false` leaves the
  index and the lock to one `records/1` after several archives. `:ok`, or
  `{:error, output}` with the exit status and the CLI's text.
  """
  @spec run(Path.t(), String.t(), keyword()) :: :ok | {:error, String.t()}
  def run(root, change, opts \\ []) do
    promoted =
      if Keyword.get(opts, :promote, true),
        do: PromotedPointers.targets(root, change),
        else: {:ok, nil}

    with {:ok, targets} <- promoted, do: archive(root, change, targets, opts)
  end

  defp archive(root, change, targets, opts) do
    skip = if Keyword.get(opts, :validate, true), do: [], else: ["--no-validate"]
    args = ["archive", change, "--yes" | skip]
    moved = Later.move(root, change)

    case System.cmd("openspec", args,
           cd: root,
           stderr_to_stdout: true,
           env: [{"OPENSPEC_TELEMETRY", "0"} | Keyword.get(opts, :env, [])]
         ) do
      {_, 0} ->
        if targets, do: PromotedPointers.record(root, archived(root, change), targets)
        if Keyword.get(opts, :records, true), do: records(root), else: :ok

      {out, status} ->
        Later.restore(moved)
        {:error, "openspec archive #{change} exited #{status}: " <> String.trim(out)}
    end
  end

  @doc "Writes the archive index and, when set, the obligation lock of `root`."
  @spec records(Path.t()) :: :ok
  def records(root) do
    ArchiveIndex.write(root)
    if Gatehouse.OpenSpec.settings(root)[:lock], do: ObligationLock.write(root)
    :ok
  end

  # The newest directory of `change`: an earlier archive may hold the name.
  defp archived(root, change) do
    dir = Path.join(Tree.changes_dir(Gatehouse.OpenSpec.settings(root)[:root]), "archive")

    [root, dir, "????-??-??-" <> change]
    |> Path.join()
    |> Path.wildcard()
    |> List.last()
    |> Path.basename()
  end
end
