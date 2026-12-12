defmodule Gatehouse.Endings do
  @moduledoc """
  The debts that end within the `bookkeeping: [notice_days:]` days
  (`verification/FR-9153`): each step's `warns:` window and each group of
  debt rows sharing a file, an owner and an end date, with its item, date,
  owner and days left. The debt check names them, and the loop's health
  pass alerts on them and opens a task to pay each.
  """

  alias Gatehouse.{Bookkeeping, Step}
  alias Gatehouse.Bookkeeping.Debt

  @gates [:precommit, :prepush, :openspec_check]

  @type ending :: %{
          key: String.t(),
          item: String.t(),
          file: String.t() | nil,
          until: Date.t(),
          owner: String.t(),
          days: non_neg_integer()
        }

  @doc """
  The endings of the checkout `root` from `today` on, nearest first.
  Options: `:steps` (default the steps of the gates `root` configures) and `:days`
  (default the project's `notice_days`).
  """
  @spec near(Path.t(), Date.t(), keyword()) :: [ending()]
  def near(root, today, opts \\ []) do
    settings = Bookkeeping.settings(root)
    days = Keyword.get(opts, :days, settings.notice_days)
    steps = Keyword.get_lazy(opts, :steps, fn -> steps(Gatehouse.Config.read(root)) end)

    for ending <- windows(steps) ++ groups(root, settings),
        left = Date.diff(ending.until, today),
        left in 0..days//1 do
      Map.put(ending, :days, left)
    end
    |> Enum.sort_by(&{&1.days, &1.key})
  end

  @doc "The text that names `ending`."
  @spec text(ending()) :: String.t()
  def text(e),
    do:
      "#{e.item}: ends on #{e.until}, #{left(e.days)} (owner #{e.owner}); pay before then, " <>
        "or move the date in a commit (verification/FR-9153)"

  defp rows(1), do: "1 debt row"
  defp rows(n), do: "#{n} debt rows"

  defp left(0), do: "today"
  defp left(1), do: "in 1 day"
  defp left(days), do: "in #{days} days"

  defp steps(config) do
    module = Gatehouse.Gates.module(config)

    if is_nil(module) or function_exported?(module, :steps, 1),
      do: @gates |> Enum.flat_map(&Gatehouse.Gates.steps(&1, config)) |> Enum.uniq_by(& &1.name),
      else: []
  end

  defp windows(steps) do
    for %Step{name: name, warns: [_ | _] = warns} <- steps,
        %Date{} = until <- [warns[:until]],
        is_binary(warns[:change]) do
      %{
        key: "window:#{name}:#{until}",
        item: "the warning of step `#{name}`",
        file: nil,
        until: until,
        owner: warns[:change]
      }
    end
  end

  @doc """
  The debt rows of `root` grouped by file, owner and end date, each as an
  ending without `days`, with `rows`, its row count.
  """
  @spec groups(Path.t(), Bookkeeping.settings()) :: [map()]
  def groups(_root, %{ratchet_table: false}), do: []

  def groups(root, settings) do
    rows =
      for path <- Debt.tracked(root, settings),
          options = Bookkeeping.ratchet(path, settings),
          options[:debt] == true,
          {:ok, text} <- [File.read(Path.join(root, path))],
          {_n, %{owner: owner, until: until} = row} <-
            Bookkeeping.numbered(Bookkeeping.kind(path, settings) || :register, text),
          is_binary(owner) and is_binary(until),
          {:ok, date} <- [Date.from_iso8601(until)],
          do: {{path, owner, date}, row.key}

    for {{path, owner, date}, keys} <- Enum.group_by(rows, &elem(&1, 0), &elem(&1, 1)) do
      shown = keys |> Enum.take(3) |> Enum.map_join(", ", &"`#{&1}`")
      more = if length(keys) > 3, do: ", ...", else: ""

      %{
        key: "debt:#{path}:#{owner}:#{date}",
        item: "#{rows(length(keys))} of `#{path}` (#{shown}#{more})",
        file: path,
        until: date,
        owner: owner,
        rows: length(keys)
      }
    end
  end
end
