defmodule Gatehouse.Review.Diff do
  @moduledoc """
  The diff a review reads (`verification/FR-906`): the working tree at
  `root` against `base`, the lines it changes in each file, the files it
  deletes, and the OpenSpec change it works under, if any.
  """
  @moduledoc tier: :public

  @type t :: %__MODULE__{
          root: Path.t(),
          base: String.t(),
          lines: %{Path.t() => [pos_integer()] | :all},
          deleted: [Path.t()],
          change: String.t() | nil
        }

  @enforce_keys [:root, :base]
  defstruct [:root, :base, :change, lines: %{}, deleted: []]

  @doc "The diff of `root` against `base`; `change:` names the change, else the commits' one `Change:` trailer."
  @spec read(Path.t(), String.t(), keyword()) :: t()
  def read(root, base, opts \\ []) do
    root = Path.expand(root)

    %__MODULE__{
      root: root,
      base: base,
      lines: Gatehouse.Mutation.Scope.changed(root, base),
      deleted: git_lines(root, ["diff", "--name-only", "--diff-filter=D", base, "--"]),
      change: Keyword.get_lazy(opts, :change, fn -> change(root, base) end)
    }
  end

  @doc "Every file the diff changes, deletes or adds."
  @spec files(t()) :: [Path.t()]
  def files(%__MODULE__{} = diff), do: Enum.sort(Enum.uniq(Map.keys(diff.lines) ++ diff.deleted))

  @doc "The text of `file` at the diff's base, or nil when the base lacks it."
  @spec at_base(t(), Path.t()) :: String.t() | nil
  def at_base(%__MODULE__{root: root, base: base}, file) do
    case System.cmd("git", ["show", "#{base}:#{file}"], cd: root, stderr_to_stdout: true) do
      {text, 0} -> text
      _ -> nil
    end
  end

  defp change(root, base) do
    root
    |> git_lines(["log", "--format=%(trailers:key=Change,valueonly)", "#{base}..HEAD"])
    |> Enum.map(&String.trim/1)
    |> Enum.uniq()
    |> case do
      [change] -> change
      _ -> nil
    end
  end

  defp git_lines(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> String.split(out, "\n", trim: true)
      _ -> []
    end
  end
end
