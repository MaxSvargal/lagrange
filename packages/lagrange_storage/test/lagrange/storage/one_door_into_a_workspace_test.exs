defmodule Lagrange.Storage.OneDoorIntoAWorkspaceTest do
  @moduledoc """
  A workspace directory is created
  by `Lagrange.Storage.Filesystem.ensure_workspace/1` and by nothing else.

  ## What goes wrong without this

  A `File.mkdir_p` on a resolved workspace path makes a directory the sandbox
  and the agent can use, but not a repository. The failure surfaces later:
  `Session.checkpoint/2` finds no history to commit onto, so the agent's first
  edit has no baseline and the code view has no history to show.

  ## The rule

  Outside `Lagrange.Storage.Filesystem`, no source file that calls
  `workspace_path/1` or `ensure_workspace/1` may call `File.mkdir_p` or the
  storage backend's `mkdir_p` at all.
  That is blunter than "not on a path derived from `workspace_path`", which
  cannot be decided by reading one file, and it is checkable.

  ## The one exception

  The delegated CLI creates the **run's** scratch directory, which is not a
  workspace. It is allowlisted by its exact text, and `the exception still
  names something real` fails if that line moves or is deleted.

  mutant: `File.mkdir_p(path)` in `Acme.Hosting.Provision.workspace_path/1` -> red, naming the file and line.
  """
  use ExUnit.Case, async: true
  # guards: sandbox requirement: a workspace is a history from the moment it exists

  @root Path.join(__DIR__, "../../../../..") |> Path.expand()

  @the_door "packages/lagrange_storage/lib/lagrange/storage/filesystem.ex"

  @resolvers ["Filesystem.workspace_path(", "Filesystem.ensure_workspace("]

  # The run's own scratch. See the moduledoc: it is not a workspace, and the
  # test below fails if this line stops existing.
  @not_a_workspace ["Files.mkdir_p(storage_path)"]

  defp source_files do
    Enum.flat_map(~w(acme acme_web), fn app ->
      Path.wildcard(Path.join([@root, "apps", app, "lib", "**", "*.ex"]))
    end) ++ Path.wildcard(Path.join([@root, "packages", "*", "lib", "**", "*.ex"]))
  end

  # Prose naming the forbidden call is not the forbidden call: this file's own
  # moduledoc and a comment in `Provision` both mention it.
  defp code_lines(path) do
    path
    |> File.read!()
    |> String.split(~s("""), parts: 3)
    |> case do
      [_before, _moduledoc, rest] -> rest
      source -> Enum.join(source)
    end
    |> String.split("\n")
    |> Enum.reject(&(&1 |> String.trim_leading() |> String.starts_with?("#")))
  end

  defp offenders do
    for path <- source_files(),
        relative = Path.relative_to(path, @root),
        relative != @the_door,
        lines = code_lines(path),
        code = Enum.join(lines, "\n"),
        Enum.any?(@resolvers, &String.contains?(code, &1)),
        line <- lines,
        line =~ ~r/\bFiles?\.mkdir_p/,
        not Enum.any?(@not_a_workspace, &String.contains?(line, &1)),
        do: {relative, String.trim(line)}
  end

  @tag subject: "Lagrange.Storage.Filesystem/search-sees-door-itself-looking"
  test "the search sees the door itself, so it is looking at real code" do
    door = Path.join(@root, @the_door)

    assert File.exists?(door), "#{@the_door} moved -- this test governs nothing"

    code = door |> code_lines() |> Enum.join("\n")

    assert String.contains?(code, "File.mkdir_p"),
           "the door no longer creates the directory; the rule below is about the wrong function"
  end

  @tag subject: "Lagrange.Storage.Filesystem/exception-still-names-something-real"
  test "the exception still names something real" do
    code = source_files() |> Enum.flat_map(&code_lines/1) |> Enum.join("\n")

    for exception <- @not_a_workspace do
      assert String.contains?(code, exception),
             """
             The allowlist entry #{inspect(exception)} matches nothing in the
             source tree. Either it moved, or it is gone -- and an allowlist
             entry nothing matches quietly widens what this test permits.
             """
    end
  end

  @tag subject: "Lagrange.Storage.Filesystem/module-resolves-workspace-path-also"
  test "no module that resolves a workspace path also creates one" do
    found = offenders()

    assert found == [],
           """
           A workspace directory is created outside `ensure_workspace/1`:

           #{Enum.map_join(found, "\n", fn {path, line} -> "  #{path}: #{line}" end)}

           D3: a workspace is created, and put under version control, in one
           place. A `mkdir_p` here produces a directory that is not a
           repository -- `Session.checkpoint/2` has nothing to commit onto and
           the code view has no history to show. Call
           `Lagrange.Storage.Filesystem.ensure_workspace/1` instead.
           """
  end
end
