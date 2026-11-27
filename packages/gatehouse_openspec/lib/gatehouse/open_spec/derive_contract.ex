defmodule Gatehouse.OpenSpec.DeriveContract do
  @moduledoc """
  Derives a missing proposed contract from a change (`verification/FR-1395`):
  its level from `.openspec.yaml`, one scenario per `{#id}` in its spec
  deltas, and each scenario's test and app from the Verify line of the task
  that names it. `derive/2` returns `:none`, `{:ok, yaml}` or `{:unplaced, yaml, ids}`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Metadata, Tasks}

  @anchor ~r/^####\s+Scenario:.*\{#([^}\s]+)\}/m
  @verify ~r/Verify:(.*)/
  @path ~r/(?:(?<root>packages\/[\w-]+|ops)\/)?(?<test>test\/[\w\/.-]+\.exs?)/
  @from ~r/packages\/([\w-]+)/

  @spec derive(Path.t(), map()) ::
          :none | {:ok, String.t()} | {:unplaced, String.t(), [String.t()]}
  def derive(root, change) do
    case ids(root, change) do
      [] -> :none
      ids -> derive_all(ids, change)
    end
  end

  defp derive_all(ids, change) do
    placed = for id <- ids, do: {id, place(id, change.tasks)}
    {found, missing} = Enum.split_with(placed, fn {_id, p} -> p end)
    yaml = render(Metadata.text(change.metadata, "level"), found)

    if missing == [], do: {:ok, yaml}, else: {:unplaced, yaml, Enum.map(missing, &elem(&1, 0))}
  end

  defp ids(root, change) do
    root
    |> Gatehouse.SourceRules.listed("#{change.dir}/specs/**/spec.md")
    |> Enum.flat_map(
      &(Regex.scan(@anchor, File.read!(Path.join(root, &1)))
        |> Enum.map(fn [_, id] -> id end))
    )
    |> Enum.uniq()
  end

  defp place(id, tasks_body) do
    tasks_body |> Tasks.parse() |> Enum.find_value(&placement(&1, id))
  end

  defp placement(task, id) do
    with true <- names?(task.text, id),
         [_, verify] <- Regex.run(@verify, task.text),
         %{"test" => test} = path <- Regex.named_captures(@path, verify),
         app when is_binary(app) <- app(path["root"], verify) do
      {app, test}
    else
      _ -> nil
    end
  end

  defp names?(text, id) do
    [req, short] = String.split(id, "/S", parts: 2) |> then(fn [r, s] -> [r, "S" <> s] end)

    String.contains?(text, id) or
      (String.contains?(text, req) and Regex.match?(~r/\b#{Regex.escape(short)}\b/, text))
  end

  defp app("ops", _verify), do: "lagrange_ops"

  defp app(root, verify) do
    case {Path.split(root), Regex.run(@from, verify)} do
      {["packages", app | _], _} -> app
      {_, [_, app]} -> app
      {_, nil} -> nil
    end
  end

  defp render(level, found) do
    scenarios =
      case found do
        [] ->
          " []\n"

        _ ->
          "\n" <>
            Enum.map_join(found, "\n", fn {id, {app, test}} ->
              "  - id: #{id}\n    test: #{test}\n    app: #{app}\n"
            end)
      end

    level = if level, do: "level: #{level}\n", else: ""

    "status: draft\n#{level}version: 1\n\nrequires: []\n\nresources: []\n\nscenarios:" <>
      scenarios
  end
end
