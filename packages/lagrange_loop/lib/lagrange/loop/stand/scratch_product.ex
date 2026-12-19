defmodule Lagrange.Loop.Stand.ScratchProduct do
  @moduledoc """
  The rehearsal's scratch product (`testing/FR-12192`): approved changes
  for `Lagrange.Loop.Stand.Fixture.repo!/3`, the same bytes for the same
  seed. Each task's module and test wait under `rehearsal/CHANGE/TASK/`
  for `Lagrange.Loop.Stand.RhCli` to copy, and `rehearsal/CHANGE/script`
  holds the change's scripted actions as `TASK TURN ACTION ARGS...` lines.
  """
  @moduledoc tier: :internal

  import Lagrange.Loop.Stand.Fixture, only: [planned: 2, tasks: 1]

  @words ~w(amber birch cedar delta ember fjord grove heron iris juniper kestrel lumen)

  @doc """
  `changes:` (default 8) approved changes of `tasks:` (default 3) tasks
  each for `seed`. The seed scripts two tasks to `fail` on their first
  turn and one to `commit`; `script:` (`%{{change, task} => [action]}`,
  one action per turn) replaces a task's line set.
  """
  def changes(seed, opts \\ []) do
    rand = :rand.seed_s(:exsss, seed)
    n = Keyword.get(opts, :changes, 8)
    t = Keyword.get(opts, :tasks, 3)
    {words, rand} = shuffle(@words, rand)
    names = for i <- 1..n, do: "rh#{i}-#{Enum.at(words, rem(i - 1, length(words)))}"
    keys = for c <- names, k <- 1..t, do: {c, "1.#{k}"}
    {picked, rand} = shuffle(keys, rand)
    seeded = Map.new(Enum.zip(Enum.take(picked, 3), [["fail"], ["fail"], ["commit"]]))
    script = Map.merge(seeded, Keyword.get(opts, :script, %{}))

    {changes, _rand} =
      Enum.map_reduce(names, rand, fn c, rand ->
        {files, rand} =
          Enum.flat_map_reduce(1..t, rand, fn k, rand ->
            {value, rand} = :rand.uniform_s(1_000_000, rand)
            {task_files(c, k, value), rand}
          end)

        lines =
          for k <- 1..t,
              {action, turn} <- Enum.with_index(Map.get(script, {c, "1.#{k}"}, []), 1),
              do: "1.#{k} #{turn} #{action}\n"

        texts = for k <- 1..t, do: "1.#{k} Write `#{module(c, k)}` and its test {tokens: 1000}"

        change =
          planned("status: approved\n", %{
            spec: nil,
            tasks: tasks(texts),
            files: Map.put(Map.new(files), "rehearsal/#{c}/script", Enum.join(lines))
          })

        {{c, change}, rand}
      end)

    Map.new(changes)
  end

  defp shuffle(list, rand) do
    {keyed, rand} =
      Enum.map_reduce(list, rand, fn x, rand ->
        {r, rand} = :rand.uniform_s(rand)
        {{r, x}, rand}
      end)

    {keyed |> Enum.sort() |> Enum.map(&elem(&1, 1)), rand}
  end

  defp task_files(change, k, value) do
    mod = module(change, k)
    path = "#{String.replace(change, "-", "_")}/t#{k}"

    [
      {"rehearsal/#{change}/1.#{k}/lib/rh/#{path}.ex",
       "defmodule #{mod} do\n  def value, do: #{value}\nend\n"},
      {"rehearsal/#{change}/1.#{k}/test/rh/#{path}_test.exs",
       "defmodule #{mod}Test do\n  use ExUnit.Case, async: true\n\n  test \"value\", do: assert(#{mod}.value() == #{value})\nend\n"}
    ]
  end

  defp module(change, k), do: "Rh.#{Macro.camelize(String.replace(change, "-", "_"))}.T#{k}"
end
