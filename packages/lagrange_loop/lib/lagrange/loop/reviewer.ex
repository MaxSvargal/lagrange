defmodule Lagrange.Loop.Reviewer do
  @moduledoc """
  The reviewer run (`coding-loop/FR-019`, `coding-loop/FR-027`): a fresh
  session on the `reviewer:` model of the change's radius, read-only
  tools, a prompt from the change and its diff, and a JSON verdict
  `pass`, `block` or `unknown` with findings. An `unknown` is asked once
  more in a new session; a second one stays `unknown`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Accounts, Config, Prompt, RolePrompt}

  @tools RolePrompt.tools(:reviewer)

  @system """
  You are the reviewer of an unattended coding loop. You read; you never edit, run or commit. \
  Judge whether the work the prompt names does what its change's proposal and specs approved, \
  and answer with the verdict the output schema asks for: `pass` when nothing blocks, `block` \
  with the findings that must change, `unknown` when you cannot tell.\
  """

  @schema %{
    "type" => "object",
    "properties" => %{
      "verdict" => %{"type" => "string", "enum" => ["pass", "block", "unknown"]},
      "findings" => %{
        "type" => "array",
        "items" => %{
          "type" => "object",
          "properties" => %{
            "file" => %{"type" => "string"},
            "line" => %{"type" => "integer"},
            "message" => %{"type" => "string"},
            "fix" => %{"type" => "string"},
            "blocking" => %{"type" => "boolean"}
          },
          "required" => ["message"]
        }
      },
      "summary" => %{"type" => "string"}
    },
    "required" => ["verdict", "findings"]
  }

  @doc "The verdict's JSON schema."
  @spec schema() :: map()
  def schema, do: @schema

  @doc "The read-only tools a reviewer session may call."
  @spec tools() :: String.t()
  def tools, do: @tools

  @doc """
  Reviews in `worktree` with `prompt`. `ctx` holds `:config`, `:radius`,
  `:agent` and `:agent_opts`, and optionally `:pool` (`Lagrange.Loop.Accounts`). `%{verdict:, findings:, session:, model:}`
  where `verdict` is `:pass`, `:block` or `:unknown`.
  """
  @spec review(Path.t(), String.t(), map()) :: map()
  def review(worktree, prompt, ctx), do: ask(worktree, prompt, ctx, 2)

  defp ask(worktree, prompt, ctx, left) do
    entry = Config.model(ctx.config, :reviewer, ctx.radius)

    request = %{
      prompt: prompt,
      system: @system,
      settings: Prompt.settings(),
      cwd: worktree,
      model: entry,
      resume: nil,
      schema: @schema,
      tools: @tools,
      env: [],
      on_call: fn _ -> :cont end
    }

    result =
      Accounts.turn(request, &ctx.agent.turn(&1, ctx.agent_opts),
        pool: Map.get_lazy(ctx, :pool, fn -> Accounts.pool(nil) end),
        machine: nil,
        waiting: fn -> :ok end,
        limit_wait: ctx.config[:limit_wait],
        notify: Map.get(ctx, :limit_notify, fn _ -> :ok end)
      )

    verdict =
      case result do
        {:ok, turn} ->
          turn.note
          |> verdict(turn.session_id, entry[:model])
          |> Map.put(:denials, denials(turn.events))

        {:error, reason} ->
          %{
            verdict: :unknown,
            findings: [],
            session: nil,
            model: entry[:model],
            error: inspect(reason)
          }
      end

    if verdict.verdict == :unknown and left > 1,
      do: ask(worktree, prompt, ctx, left - 1),
      else: verdict
  end

  defp verdict(%{"verdict" => v, "findings" => findings}, session, model)
       when v in ["pass", "block", "unknown"] and is_list(findings) do
    %{
      verdict: String.to_existing_atom(v),
      findings: Enum.map(findings, &finding/1),
      session: session,
      model: model
    }
  end

  defp verdict(_note, session, model),
    do: %{verdict: :unknown, findings: [], session: session, model: model}

  defp denials(events) do
    for %{"type" => "result"} = e <- events, d <- e["permission_denials"] || [] do
      %{"tool" => d["tool_name"], "input" => d["tool_input"]}
    end
  end

  defp finding(f) do
    %{
      step: "review",
      file: f["file"],
      line: f["line"],
      message: f["message"] || "",
      fix: f["fix"],
      blocking: Map.get(f, "blocking", true)
    }
  end
end
