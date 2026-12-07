defmodule Lagrange.Loop.Plan do
  @moduledoc """
  The plan `mix lagrange.loop run --dry-run` prints without calling the
  agent: the settings' refusals, the open tasks in run order, the batches
  their write sets form, each batch's coder model, and the first prompt.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Batch, Config, Handoff, Prompt, Schedule, Skills, Tasks}

  @doc "The plan of `changes` in the repository at `root`."
  @spec text(Path.t(), [String.t()], keyword()) :: String.t()
  def text(root, changes, opts \\ []) do
    root = Path.expand(root)

    case safe_config(root) do
      {:error, reason} ->
        "the loop would refuse to start: #{reason}\n"

      {:ok, config} ->
        base = opts[:base] || Gatehouse.Base.ref(root)
        tasks = Enum.flat_map(changes, &Tasks.open(root, &1))
        batches = batches(root, tasks, config)

        header = [
          "base: #{base}",
          "gate: #{config[:gate]}, finish gate: #{config[:finish_gate]}, repairs: #{config[:repairs]}",
          "batch_tasks: #{config[:batch_tasks]}, session_tokens: #{config[:session_tokens]}, soft_share: #{config[:soft_share]}",
          ""
        ]

        body =
          batches
          |> Enum.with_index(1)
          |> Enum.map(fn {{model, tasks}, i} ->
            "session #{i} on #{model}: " <> Enum.map_join(tasks, ", ", &"#{&1.change} #{&1.id}")
          end)

        waits =
          for task <- tasks, group = Schedule.waits_on(tasks, task) do
            "#{task.change} #{task.id} waits on group #{group}"
          end

        body = body ++ waits

        first =
          case tasks do
            [] ->
              ["", "no open task waits for a run"]

            [task | _] ->
              skill =
                case Skills.find(root, config[:skills][:code],
                       config_dir: Config.config_dir(config)
                     ) do
                  {:ok, invoked} -> invoked
                  :error -> nil
                end

              ctx = %{
                task: task,
                skill: skill,
                fixed:
                  Prompt.fields(
                    "<worktree>",
                    task,
                    config,
                    Config.model(config, :coder, Tasks.radius(root, task.change)),
                    0
                  ),
                findings: [],
                handoff: Handoff.build(root, task.change, base, [], nil),
                brief: if(skill, do: "", else: Handoff.brief(root, task.change, task.text)),
                switch: nil
              }

              ["", "first prompt:", Prompt.first(ctx)]
          end

        Enum.join(header ++ body ++ first, "\n") <> "\n"
    end
  end

  defp safe_config(root) do
    config = Config.load(root)

    if config[:tier] == :delegated_cli,
      do: {:ok, config},
      else: {:error, "loop: [tier: #{inspect(config[:tier])}] is not :delegated_cli"}
  rescue
    e in ArgumentError -> {:error, Exception.message(e)}
  end

  # The runner's order (`coding-loop/FR-348`): `Schedule.next/4` picks each
  # task against the open batch, as the runner does at a task boundary.
  defp batches(root, tasks, config) do
    model_of = fn task ->
      Config.model(config, :coder, Tasks.radius(root, task.change))[:model]
    end

    refusal = fn batch, task ->
      Batch.refusal(
        batch,
        task,
        model_of.(task),
        :line,
        config[:batch_tasks],
        config[:batch_rule],
        config[:batch_affinity]
      )
    end

    tasks
    |> fold(nil, [], refusal, model_of, config[:batch_rule])
    |> Enum.map(fn {batch, list} -> {batch.model, list} end)
  end

  defp fold([], _open, acc, _refusal, _model_of, _rule), do: Enum.reverse(acc)

  defp fold(tasks, open, acc, refusal, model_of, rule) do
    batch = if open, do: elem(open, 0)
    {task, rest, _ahead} = Schedule.next(tasks, batch, rule, &is_nil(refusal.(batch, &1)))

    {open, acc} =
      if open && is_nil(refusal.(batch, task)) do
        {batch, list} = open
        {{Batch.add(batch, task), list ++ [task]}, acc}
      else
        acc = if open, do: [open | acc], else: acc
        {{Batch.new(task, model_of.(task), :line), [task]}, acc}
      end

    case rest do
      [] -> Enum.reverse([open | acc])
      _ -> fold(rest, open, acc, refusal, model_of, rule)
    end
  end
end
