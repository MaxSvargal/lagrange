defmodule Lagrange.Dotenv do
  @moduledoc "Reads the project's `.env` into the environment, never over a set variable (`platform/FR-227`, `platform/FR-337`)."

  @doc "Sets each variable of the project's `.env` (the main checkout's from a worktree) that the shell has not set."
  @spec load() :: :ok
  def load do
    root =
      File.cwd!()
      |> Stream.iterate(&Path.dirname/1)
      |> Stream.chunk_every(2, 1)
      |> Enum.find_value(fn
        [dir, dir] -> File.cwd!()
        [dir, _parent] -> if File.exists?(Path.join(dir, ".git")), do: dir
      end)

    local = Path.join(root, ".env")
    git = Path.join(root, ".git")

    file =
      with false <- File.exists?(local),
           true <- File.regular?(git),
           "gitdir: " <> gitdir <- String.trim(File.read!(git)) do
        gitdir |> Path.expand(root) |> Path.join("../../../.env") |> Path.expand()
      else
        _own_or_none -> local
      end

    if File.exists?(file) do
      file
      |> File.read!()
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))
      |> Enum.each(fn line ->
        with [key, value] <- String.split(line, "=", parts: 2),
             key = key |> String.replace_prefix("export ", "") |> String.trim(),
             nil <- System.get_env(key) do
          System.put_env(key, value |> String.trim() |> String.trim("\"") |> String.trim("'"))
        end
      end)
    end

    :ok
  end
end
