defmodule Gatehouse.Touched do
  @moduledoc """
  The files a run's diff touches, read once from the diff against the base
  the hygiene rules use (`Gatehouse.Base`), so that a limit finding counts
  only for the diff that touched a file its row measures
  (`verification/FR-1092`). A run with no base to diff against, on the base
  itself or outside a checkout, touches `:all`, and every finding counts.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Base, Config}

  @type t :: :all | MapSet.t(String.t())

  @doc "The paths under `root` the diff against its base touches, or `:all` with no base."
  @spec files(Path.t()) :: t()
  def files(root \\ Config.root()) do
    ref = Base.ref(root)

    with true <- top?(root),
         nil <- Base.skip(root, ref),
         {:ok, changes} <- Base.changes(root, ref) do
      MapSet.new(changes, &elem(&1, 1))
    else
      _no_base -> :all
    end
  end

  # ⚠️ A diff is read only at a checkout's top: a directory inside another repository's
  # tree is not its own work.
  defp top?(root) do
    match?(
      {"\n", 0},
      System.cmd("git", ["rev-parse", "--show-prefix"], cd: root, stderr_to_stdout: true)
    )
  end

  @doc "Whether `touched` holds any of `paths`; `:all` holds every path."
  @spec any?(t(), Enumerable.t()) :: boolean()
  def any?(:all, _paths), do: true
  def any?(touched, paths), do: Enum.any?(paths, &MapSet.member?(touched, &1))

  @doc "Whether `touched` holds a path under any of `dirs`; `:all` holds every path."
  @spec under?(t(), [String.t()]) :: boolean()
  def under?(:all, _dirs), do: true

  def under?(touched, dirs) do
    prefixes = Enum.map(dirs, &(String.trim_trailing(&1, "/") <> "/"))
    Enum.any?(touched, &String.starts_with?(&1, prefixes))
  end
end
