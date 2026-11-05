defmodule Gatehouse.OpenSpec.Validity do
  @moduledoc """
  Every change and every capability spec still parses: the `validate:`
  command (`openspec validate --all`), shelled out to rather than
  re-implemented, with the schemas in `priv/openspec/schemas/` as the
  CLI's user tier, so a repository's own `openspec/schemas/<name>/`
  overrides them. ERROR level only, no `--strict`. `tolerated_invalid:` is
  a ratchet: an entry that validates again is itself a finding. A command that
  cannot run is a finding too, since nothing was validated (`testing/FR-924`).
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @install "npm install -g @fission-ai/openspec"

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)

    if File.dir?(Path.join(root, Gatehouse.OpenSpec.Tree.changes_dir(settings[:root]))) do
      case failed_items(root, settings[:validate]) do
        {:ok, failed} ->
          grade(failed, settings[:tolerated_invalid])

        {:error, reason} ->
          [%Finding{rule: "openspec validate", message: reason}]

        :no_cli ->
          [%Finding{rule: "openspec validate", message: absent(settings[:validate])}]
      end
    else
      []
    end
  end

  @doc """
  The names (`change/<id>`, `spec/<capability>`) the validate command
  rejects in the tree at `root`, `:no_cli` when it is not on PATH, or `{:error,
  reason}` when it exits non-zero without rejecting anything.
  """
  @spec failed_items(Path.t(), [String.t()]) ::
          {:ok, [String.t()]} | :no_cli | {:error, String.t()}
  def failed_items(root, [command | args] = validate \\ Gatehouse.OpenSpec.settings()[:validate]) do
    if System.find_executable(command) do
      {output, status} =
        System.cmd(command, args,
          cd: root,
          env: [{"XDG_DATA_HOME", Application.app_dir(:gatehouse_openspec, "priv")}],
          stderr_to_stdout: true
        )

      case {failed(output), status} do
        {[], status} when status != 0 ->
          {:error, "`#{Enum.join(validate, " ")}` exited #{status}: #{String.trim(output)}"}

        {items, _status} ->
          {:ok, items}
      end
    else
      :no_cli
    end
  end

  # Validates the change `id` alone and strictly: the `validate` command
  # with `--all` replaced by `id --strict`. `{:error, reason}` holds the
  # validator's issue lines, or why it could not run.
  @doc false
  @spec change(Path.t(), String.t(), [String.t()]) :: :ok | {:error, String.t()}
  def change(root, id, validate \\ Gatehouse.OpenSpec.settings()[:validate]) do
    [command | args] = Enum.uniq(List.delete(validate, "--all") ++ [id, "--strict"])

    if System.find_executable(command) do
      case System.cmd(command, args,
             cd: root,
             env: [{"XDG_DATA_HOME", Application.app_dir(:gatehouse_openspec, "priv")}],
             stderr_to_stdout: true
           ) do
        {_output, 0} -> :ok
        {output, _status} -> {:error, issues(output)}
      end
    else
      {:error, absent(validate)}
    end
  end

  defp issues(output) do
    lines =
      for line <- String.split(output, "\n"),
          line = String.trim(line),
          String.starts_with?(line, "✗"),
          do: line |> String.trim_leading("✗") |> String.trim()

    if lines == [], do: String.trim(output), else: Enum.join(lines, "; ")
  end

  defp absent([command | _] = validate) do
    "`#{command}` is not on PATH, so `#{Enum.join(validate, " ")}` did not run; " <>
      "install it with `#{@install}`"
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
