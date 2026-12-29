defmodule Lagrange.Hosting.Test.ConflictedWorkspace do
  @moduledoc "A git workspace whose open merge left conflict markers in `page.txt`."

  @spec conflicted!(String.t()) :: :ok
  def conflicted!(root) do
    git(root, ["init", "-q", "-b", "main"])
    write_commit!(root, "base\n")
    git(root, ["checkout", "-q", "-b", "side"])
    write_commit!(root, "side\n")
    git(root, ["checkout", "-q", "main"])
    write_commit!(root, "main\n")
    {_out, 1} = System.cmd("git", ["-C", root, "merge", "-q", "side"], stderr_to_stdout: true)
    true = File.read!(Path.join(root, "page.txt")) =~ "<<<<<<<"
    :ok
  end

  @spec git(String.t(), [String.t()]) :: String.t()
  def git(root, args) do
    {out, 0} = System.cmd("git", ["-C", root | args], stderr_to_stdout: true)
    String.trim(out)
  end

  defp write_commit!(root, text) do
    File.write!(Path.join(root, "page.txt"), text)
    git(root, ["add", "-A"])
    identity = ["-c", "user.name=t", "-c", "user.email=t@example.com"]
    git(root, identity ++ ["commit", "-q", "-m", String.trim(text)])
  end
end
