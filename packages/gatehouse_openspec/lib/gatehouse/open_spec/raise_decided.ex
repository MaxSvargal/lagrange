defmodule Gatehouse.OpenSpec.RaiseDecided do
  @moduledoc """
  A raised limit row names the change that decided it
  (`verification/FR-1093`): for each row `Gatehouse.Bookkeeping.Raises`
  reads as raised with a `# change: <id>` tail, the change is open
  (`changes/<id>`) or archived (`changes/archive/<date>-<id>`), and its
  `design.md` names the row's file or its key. Either missing blocks. A
  raised row with no tail is the `bookkeeping.raises` step's finding, not
  this one's.
  """

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @impl true
  def blocking?, do: true

  @impl true
  def findings(root) do
    dir = Path.join(root, Gatehouse.OpenSpec.settings(root)[:root])

    for raise <- Gatehouse.Bookkeeping.Raises.raised(root),
        raise.change != nil,
        message = message(raise, change_dir(dir, raise.change)),
        do: %Finding{
          rule: "raise decided",
          file: raise.file,
          line: raise.line,
          blocking: true,
          message: message
        }
  end

  defp message(raise, nil),
    do: "#{name(raise)}names change `#{raise.change}`, which is neither open nor archived"

  defp message(raise, change) do
    design =
      case File.read(Path.join(change, "design.md")) do
        {:ok, text} -> text
        {:error, _} -> ""
      end

    unless String.contains?(design, raise.file) or
             (raise.key != "" and String.contains?(design, raise.key)) do
      "#{name(raise)}names change `#{raise.change}`, whose design.md names neither " <>
        "`#{raise.file}` nor `#{raise.key}`; decide the raise there or keep the row at #{raise.from}"
    end
  end

  defp change_dir(dir, id) do
    open = Path.join([dir, "changes", id])

    cond do
      id == "archive" -> nil
      File.dir?(open) -> open
      true -> dir |> Path.join("changes/archive/*-#{id}") |> Path.wildcard() |> List.first()
    end
  end

  defp name(%{key: "", from: from, to: to}), do: "the row (#{from} -> #{to}) "
  defp name(%{key: key, from: from, to: to}), do: "`#{key}` (#{from} -> #{to}) "
end
