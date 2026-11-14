defmodule Gatehouse.Preflight.Unlocked do
  @moduledoc """
  A tracked `package.json` that depends on Playwright with no tracked
  `package-lock.json` beside it still needs its `node_modules`, and the lock
  check never sees it (`testing/FR-1236`).
  """
  @moduledoc tier: :internal

  @playwright ~w(playwright @playwright/test)

  @doc """
  `[{input, fix}]` gaps for the unlocked package.json files of `root`; `locked`
  the dirs with a tracked lock, `needed` the dirs a step of the run uses (its
  `npm` field) or `:all`.
  """
  @spec gaps(Path.t(), [String.t()], [String.t()] | :all) :: [{String.t(), String.t()}]
  def gaps(root, locked, needed \\ :all) do
    case System.cmd("git", ["ls-files", "-z", "--", "package.json", "*/package.json"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        for file <- String.split(out, "\0", trim: true),
            not String.contains?(file, "node_modules/"),
            dir = Path.dirname(file),
            dir not in locked,
            needed == :all or dir in needed,
            dep = dependency(Path.join(root, file)),
            not File.dir?(Path.join([root, dir, "node_modules", dep])) do
          {"#{file} depends on #{dep} and #{dir}/node_modules/#{dep} is missing (no package-lock.json is tracked)",
           "npm install --prefix #{dir}"}
        end

      _ ->
        []
    end
  end

  defp dependency(file) do
    with {:ok, text} <- File.read(file),
         {:ok, %{} = json} <- JSON.decode(text) do
      declared =
        Map.merge(Map.get(json, "dependencies", %{}), Map.get(json, "devDependencies", %{}))

      Enum.find(@playwright, &Map.has_key?(declared, &1))
    else
      _ -> nil
    end
  end
end
