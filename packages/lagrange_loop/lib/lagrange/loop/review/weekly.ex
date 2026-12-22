defmodule Lagrange.Loop.Review.Weekly do
  @moduledoc """
  The inputs of the weekly review (`coding-loop/FR-1907`): the week's daily
  reports, the recurring findings, the most changed library files with the
  census rows of their packages, the census of the week before and the five
  nearest debt rows, each with what pays it (design D10).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Inbox, Prompt}
  alias Lagrange.Loop.Review
  alias Lagrange.Loop.Review.Findings
  alias Lagrange.Loop.Steward.Repository

  @report_bytes 2500
  @census_bytes 4000

  @doc "The prompt parts of the weekly review of `root` and its context, `{parts, %{debt: lines}}`."
  @spec inputs(Path.t(), Path.t(), String.t(), DateTime.t()) :: {[String.t()], map()}
  def inputs(root, dir, date, now) do
    daily = Path.join(Path.dirname(dir), "daily")

    reports =
      for path <- Path.wildcard(Path.join(daily, "*.md")) |> Enum.sort() |> Enum.take(-7),
          do: "### #{Path.basename(path)}\n" <> Prompt.text(File.read!(path), @report_bytes, path)

    census = Gatehouse.Tests.Census.rows(root)
    written = Path.join(dir, date <> ".census.tsv")
    File.write!(written, Gatehouse.Tests.Census.render(census))

    before =
      case Path.wildcard(Path.join(dir, "*.census.tsv"))
           |> Enum.sort()
           |> Enum.filter(&(Path.basename(&1) < date)) do
        [] -> "none"
        older -> older |> List.last() |> then(&Prompt.text(File.read!(&1), @census_bytes, &1))
      end

    debt = debt(root, now)
    changed = changed(root)
    packages = MapSet.new(changed, &package/1)
    rows = for r <- census, r.package in packages, do: r

    recur =
      for i <- Inbox.rows(Repository.name(root)),
          String.starts_with?(i.key || "", "alert:recur:"),
          do: "- #{i.key}: #{i.reason}"

    {[
       "Daily reports of the week:\n" <>
         if(reports == [], do: "none", else: Enum.join(reports, "\n")),
       "Recurring findings:\n" <> Review.lines_or_none(recur),
       "The 10 library files with the most commits in 7 days:\n" <>
         Review.lines_or_none(Enum.map(changed, &"- #{&1}")),
       "Census rows of their packages:\n" <>
         Prompt.text(Gatehouse.Tests.Census.render(rows), @census_bytes, written),
       "Census of the week before:\n" <> before,
       "The five nearest debt rows:\n" <> Review.lines_or_none(debt)
     ], %{findings: [], effects: [], debt: debt}}
  end

  defp endings(root, now) do
    Gatehouse.Endings.near(root, DateTime.to_date(now), days: 36_500)
  rescue
    error ->
      [
        %{
          key: "unread",
          item: "the debt rows do not read: #{Exception.message(error)}",
          file: nil,
          until: DateTime.to_date(now),
          owner: "none",
          days: 0
        }
      ]
  end

  # Design D10: the five nearest debt rows of `root`, each with the open draft naming its
  # file or the open item the health pass opened for it.
  defp debt(root, now) do
    drafts = Findings.open_drafts(root)
    items = Inbox.rows(Repository.name(root))

    for e <- Enum.take(endings(root, now), 5) do
      pays =
        Enum.find_value(drafts, fn {id, text} ->
          if e.file && text =~ e.file, do: "draft #{id}"
        end) ||
          Enum.find_value(items, fn i ->
            if String.ends_with?(i.key || "", e.key), do: "item #{i.key}"
          end) ||
          "none"

      "- #{e.until} (#{e.days} days): #{e.item}, owner #{e.owner}; paid by #{pays}"
    end
  end

  defp changed(root) do
    case Git.run(root, ["log", "--since=7.days", "--name-only", "--format=", "refs/heads/main"]) do
      {:ok, out} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.filter(&(String.contains?(&1, "lib/") and String.ends_with?(&1, ".ex")))
        |> Enum.frequencies()
        |> Enum.sort_by(fn {path, n} -> {-n, path} end)
        |> Enum.take(10)
        |> Enum.map(&elem(&1, 0))

      {:error, _} ->
        []
    end
  end

  defp package(path) do
    case Path.split(path) do
      [top, name | _] when top in ["packages", "apps"] -> name
      _ -> nil
    end
  end
end
