defmodule Gatehouse.Packages do
  @moduledoc """
  The npm packages a checkout tracks and those whose install is missing
  (`testing/FR-1295`, `testing/FR-1839`).
  """
  @moduledoc tier: :internal

  # A lane's setup installs these (`mix gatehouse.lane.new`).
  @installed ["assets"]

  @doc "The directories beside each `package.json` that `root` tracks, `.` for its root."
  @spec dirs(Path.t()) :: [Path.t()]
  def dirs(root) do
    case System.cmd("git", ["ls-files", "--", ":(glob)**/package.json"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {files, 0} ->
        for file <- String.split(files, "\n", trim: true),
            dir = Path.dirname(file),
            "node_modules" not in Path.split(dir),
            do: dir

      _ ->
        []
    end
  end

  @doc "The directories a lane's setup installs that have no `node_modules`."
  @spec missing(Path.t()) :: [Path.t()]
  def missing(root) do
    for dir <- dirs(root),
        dir in @installed,
        not File.dir?(Path.join([root, dir, "node_modules"])),
        do: dir
  end
end
