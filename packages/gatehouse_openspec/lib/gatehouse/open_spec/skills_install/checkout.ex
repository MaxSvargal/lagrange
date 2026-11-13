defmodule Gatehouse.OpenSpec.SkillsInstall.Checkout do
  @moduledoc """
  The operator role's view of its git checkout (`coding-loop/FR-383`):
  which targets git tracks, and the marked block of the exclude file
  `git rev-parse --git-path info/exclude` names, which lists every path
  the operator's record owns. Nothing here edits a tracked `.gitignore`.
  """
  @moduledoc tier: :internal

  @block_start "# gatehouse.openspec.skills operator"
  @block_end "# end gatehouse.openspec.skills operator"

  @doc "The checkout around `root`: its exclude file and the root's prefix, or nil outside git."
  def open(root) do
    with {out, 0} <-
           System.cmd(
             "git",
             ["-C", root, "rev-parse", "--git-path", "info/exclude", "--show-prefix"],
             stderr_to_stdout: true
           ),
         [exclude | rest] <- String.split(out, "\n") do
      %{exclude: Path.expand(exclude, root), prefix: rest |> List.first("") |> String.trim()}
    else
      _ -> nil
    end
  end

  @doc "The files among the target keys that git tracks; none outside a checkout."
  def tracked(nil, _root, _keys), do: MapSet.new()

  def tracked(_checkout, root, keys) do
    files = keys |> Enum.map(&(&1 |> String.split("#") |> hd())) |> Enum.uniq()

    case System.cmd("git", ["-C", root, "ls-files", "-z", "--" | files], stderr_to_stdout: true) do
      {out, 0} -> out |> String.split(<<0>>, trim: true) |> MapSet.new()
      _ -> MapSet.new()
    end
  end

  @doc "The lines the block should hold for `record` that it does not."
  def unexcluded(checkout, record, local) do
    {_rest, block} = read(checkout)
    checkout |> lines(record, local) |> Enum.reject(&(&1 in block))
  end

  @doc "Rewrites the block to list what `record` owns, and removes it when the record is empty."
  def write(checkout, record, local) do
    {rest, block} = read(checkout)
    lines = lines(checkout, record, local)

    if lines != block do
      kept = rest |> Enum.join("\n") |> String.trim_trailing()
      added = if lines == [], do: [], else: [@block_start | lines] ++ [@block_end]
      text = [kept | added] |> Enum.reject(&(&1 == "")) |> Enum.join("\n")
      File.mkdir_p!(Path.dirname(checkout.exclude))
      File.write!(checkout.exclude, if(text == "", do: "", else: text <> "\n"))
    end

    :ok
  end

  # A skill file is excluded by its skill folder, an MCP entry by its file,
  # and the local record itself once it holds a row.
  defp lines(checkout, record, local) do
    paths =
      for key <- Map.keys(record) do
        case {String.split(key, "#"), Path.split(key)} do
          {[file, _server], _} -> file
          {_, [a, b, skill, _ | _]} -> Path.join([a, b, skill]) <> "/"
          _ -> key
        end
      end

    paths = if record == %{}, do: paths, else: [local | paths]
    paths |> Enum.uniq() |> Enum.sort() |> Enum.map(&("/" <> checkout.prefix <> &1))
  end

  defp read(checkout) do
    text =
      case File.read(checkout.exclude) do
        {:ok, text} -> text
        {:error, _} -> ""
      end

    {before, rest} = text |> String.split("\n") |> Enum.split_while(&(&1 != @block_start))
    {block, after_block} = Enum.split_while(rest, &(&1 != @block_end))
    {before ++ Enum.drop(after_block, 1), Enum.drop(block, 1)}
  end
end
