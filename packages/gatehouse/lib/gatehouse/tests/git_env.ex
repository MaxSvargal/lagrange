defmodule Gatehouse.Tests.GitEnv do
  @moduledoc """
  The git environment of a test VM, set once before its first test by
  `Gatehouse.Tests.Recorder.attach/0`.

  `isolate/0` removes the variables that name a repository (`GIT_DIR`,
  `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_COMMON_DIR`, `GIT_OBJECT_DIRECTORY`,
  `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_PREFIX`), which a git hook, a
  linked worktree's gate or a caller's shell hands every child: a test's
  `git init` in a temporary directory would otherwise re-initialise the
  caller's repository, and `git init --bare` set its `core.bare`
  (`testing/FR-9160`). It removes the config a caller passed through
  `GIT_CONFIG_PARAMETERS` or `GIT_CONFIG_COUNT`, and points every `git` at
  `priv/test_gitconfig` in place of the host's user, XDG and system config
  (`testing/FR-1443`).
  """
  @moduledoc tier: :public

  @location ~w(GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_PREFIX)

  @doc "The variables that name a repository, which `isolate/0` removes."
  @spec location() :: [String.t()]
  def location, do: @location

  @doc "Removes the repository and caller config variables and sets the shipped config; returns `:ok`."
  @spec isolate() :: :ok
  def isolate do
    for {name, _} <- System.get_env(),
        name in @location or name in ["GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT"] or
          String.starts_with?(name, ["GIT_CONFIG_KEY_", "GIT_CONFIG_VALUE_"]),
        do: System.delete_env(name)

    System.put_env(%{
      "GIT_CONFIG_GLOBAL" => Application.app_dir(:gatehouse, "priv/test_gitconfig"),
      "GIT_CONFIG_NOSYSTEM" => "1"
    })
  end
end
