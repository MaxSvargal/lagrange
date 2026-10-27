defmodule Gatehouse.OpenSpec.Validity do
  @moduledoc """
  Every change and every capability spec still parses: the `validate:`
  command (`openspec validate --all`), shelled out to rather than
  re-implemented, with the schemas in `priv/openspec/schemas/` as the
  CLI's user tier, so a repository's own `openspec/schemas/<name>/`
  overrides them. ERROR level only, no `--strict`. `tolerated_invalid:` is
  a ratchet: an entry that validates again is itself a finding.
  """

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)

    if File.dir?(Path.join(root, Gatehouse.OpenSpec.Tree.changes_dir(settings[:root]))) do
      case failed_items(root, settings[:validate]) do
        {:ok, failed} ->
          grade(failed, settings[:tolerated_invalid])

        :no_cli ->
          Mix.shell().info([
            :yellow,
            "note: `#{hd(settings[:validate])}` is not on PATH, so `#{Enum.join(settings[:validate], " ")}` did not run.",
            :reset
          ])

          []
      end
    else
      []
    end
  end

  @doc """
  The names (`change/<id>`, `spec/<capability>`) the validate command
  rejects in the tree at `root`, or `:no_cli` when it is not on PATH.
  """
  @spec failed_items(Path.t(), [String.t()]) :: {:ok, [String.t()]} | :no_cli
  def failed_items(root, [command | args] \\ Gatehouse.OpenSpec.settings()[:validate]) do
    if System.find_executable(command) do
      {output, _status} =
        System.cmd(command, args,
          cd: root,
          env: [{"XDG_DATA_HOME", Application.app_dir(:gatehouse_openspec, "priv")}],
          stderr_to_stdout: true
        )

      {:ok, failed(output)}
    else
      :no_cli
    end
  end

  @doc false
  def failed(output) do
    output
    |> String.split("\n")
    |> Enum.flat_map(fn line ->
      case Regex.run(~r/^\s*\x{2717}\s+(\S+)$/u, String.trim_trailing(line)) do
        [_, id] -> [id]
        nil -> []
      end
    end)
  end

  defp grade(failed, tolerated) do
    invalid =
      for id <- failed -- tolerated do
        [type | _] = String.split(id, "/", parts: 2)

        %Finding{
          rule: "openspec validate",
          file: id,
          message:
            "no longer validates; read why with `openspec validate #{List.last(String.split(id, "/"))} --type #{type}`"
        }
      end

    fixed =
      for id <- tolerated -- failed,
          do: %Finding{
            rule: "openspec validate",
            file: id,
            message: "validates now; remove it from `tolerated_invalid:`"
          }

    invalid ++ fixed
  end
end
