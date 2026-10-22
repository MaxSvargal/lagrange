defmodule Gatehouse.OpenSpec.TreeFixture do
  @moduledoc "Writes files of a fixture OpenSpec project under a test's tmp dir."

  def put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  def change(root, id, files \\ %{}) do
    put(root, "openspec/changes/#{id}/.openspec.yaml", "status: draft\n")
    for {path, body} <- files, do: put(root, "openspec/changes/#{id}/#{path}", body)
    :ok
  end

  def config(root, openspec) do
    put(root, ".gatehouse.exs", inspect(extensions: [Gatehouse.OpenSpec], openspec: openspec))
  end

  def git(root, args), do: {_, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)

  def git_init(root) do
    git(root, ~w(init -q -b main))
    git(root, ~w(config user.email t@example.com))
    git(root, ~w(config user.name t))
    git(root, ~w(config commit.gpgsign false))
  end

  def commit(root, message) do
    git(root, ~w(add -A))
    git(root, ["commit", "-q", "--no-verify", "-m", message])
  end

  def messages(findings), do: Enum.map(findings, &Gatehouse.Finding.describe/1)
end
