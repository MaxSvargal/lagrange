defmodule Gatehouse.OpenSpec.Archive do
  @moduledoc """
  Archives a change: `openspec archive CHANGE --yes`, then the archive
  index (`verification/FR-1291`) and, when `openspec: [lock:]` is set, the
  obligation lock rewritten from the living specs (`verification/FR-1301`).
  The deferred tasks of a change whose open tasks are all deferred move to
  their targets first (`verification/FR-10633`). A refused archive writes
  nothing.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{ArchiveIndex, Later, ObligationLock}

  @doc """
  Archives `change` under `root`. `env:` adds variables to the `openspec`
  run; `validate: false` skips its validation. `:ok`, or `{:error, output}`
  with the exit status and the CLI's text.
  """
  @spec run(Path.t(), String.t(), keyword()) :: :ok | {:error, String.t()}
  def run(root, change, opts \\ []) do
    skip = if Keyword.get(opts, :validate, true), do: [], else: ["--no-validate"]
    args = ["archive", change, "--yes" | skip]
    moved = Later.move(root, change)

    case System.cmd("openspec", args,
           cd: root,
           stderr_to_stdout: true,
           env: [{"OPENSPEC_TELEMETRY", "0"} | Keyword.get(opts, :env, [])]
         ) do
      {_, 0} ->
        ArchiveIndex.write(root)
        if Gatehouse.OpenSpec.settings(root)[:lock], do: ObligationLock.write(root)
        :ok

      {out, status} ->
        Later.restore(moved)
        {:error, "openspec archive #{change} exited #{status}: " <> String.trim(out)}
    end
  end
end
