defmodule Lagrange.Loop.ArchiveGate do
  @moduledoc """
  The gate of an archive run (`coding-loop/FR-269`): the `archive_gate:`
  commands, and the split of the finish gate's steps into those whose input
  key the archive diff changed, which run, and those it left unchanged,
  which the base's pass covers.
  """
  @moduledoc tier: :internal

  alias Gatehouse.StepKey

  @doc "Runs each command of `commands` in `dir`; one finding per failed command."
  @spec commands(Path.t(), [String.t()]) :: [map()]
  def commands(dir, commands) do
    for cmd <- commands,
        {out, status} =
          Lagrange.Loop.Spawn.cmd("sh", ["-c", cmd],
            cd: dir,
            stderr_to_stdout: true,
            deadline: 3_600_000
          ),
        status != 0 do
      %{
        step: "archive_gate",
        file: nil,
        line: nil,
        message: "`#{cmd}` exited #{status}: " <> String.slice(out, -2000, 2000),
        fix: nil,
        owner: :agent
      }
    end
  end

  @doc """
  `%{run: names, reused: names}` of `steps` for the diff from `base_tree` to
  `archived_tree` in `root`. A step with no key on either tree runs.
  """
  @spec split([Gatehouse.Step.t()], Path.t(), String.t(), String.t()) :: %{
          run: [String.t()],
          reused: [String.t()]
        }
  def split(steps, root, base_tree, archived_tree) do
    inputs = Map.new(steps, &{&1.name, &1.name})
    before = StepKey.keys(steps, inputs, root, tree: base_tree)
    after_ = StepKey.keys(steps, inputs, root, tree: archived_tree)

    {reused, run} =
      Enum.split_with(steps, fn step ->
        key = Map.get(after_, step.name)
        key != nil and key == Map.get(before, step.name)
      end)

    %{run: Enum.map(run, & &1.name), reused: Enum.map(reused, & &1.name)}
  end
end
