defmodule Lagrange.Loop.Turn.Review do
  @moduledoc """
  The review kind (`coding-loop/FR-019`, `coding-loop/FR-027`): a fresh
  session on the `reviewer:` model of the change's radius, read-only tools, a
  prompt from the change and its diff, and a JSON verdict `pass`, `block` or
  `unknown` with findings. An `unknown` is asked once more in a new session;
  a second one stays `unknown`. The prompt goes to a model whose window holds it.
  A turn that writes nothing is the harness's: asked again on the `fallback:`
  model, never counted as an `unknown`, and returned `empty`. A turn runs through `Lagrange.Loop.Turn.run/4`
  under the walls every kind keeps, takes the machine's turn slot and returns
  its figures as `:turns`; a turn that fails is not asked again
  (`coding-loop/FR-284`).
  """
  @moduledoc tier: :internal

  use Lagrange.Loop.Turn

  alias Lagrange.Loop.{Accounts, Agent, Config, Prompt, RolePrompt, Turn}
  alias Lagrange.Loop.Agent.Stream

  @tools RolePrompt.tools(:reviewer)
  @empty_output 20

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
            "blocking" => %{"type" => "boolean"},
            "severity" => %{"type" => "string", "enum" => ["high", "medium", "low"]},
            "input" => %{"type" => "string"},
            "area" => %{
              "type" => "string",
              "enum" => ["money", "stock", "access", "tenant", "other"]
            }
          },
          "required" => ["message"]
        }
      },
      "summary" => %{"type" => "string"},
      "unread" => %{"type" => "array", "items" => %{"type" => "string"}},
      "checklist" => %{
        "type" => "array",
        "items" => %{
          "type" => "object",
          "properties" => %{
            "subject" => %{"type" => "string"},
            "answer" => %{"type" => "string", "enum" => ["met", "scr", "departed", "missing"]},
            "evidence" => %{"type" => "string"}
          },
          "required" => ["subject", "answer"]
        }
      }
    },
    "required" => ["verdict", "findings"]
  }

  @impl true
  def name, do: :review

  @impl true
  def entry(_task, ctx), do: Map.get(ctx, :role) || :reviewer

  @impl true
  def tools(_ctx), do: @tools

  @impl true
  def schema, do: @schema

  @impl true
  def system(_ctx), do: @system

  @impl true
  def settings(_ctx), do: Prompt.settings()

  @impl true
  def agents(_ctx), do: nil

  @impl true
  def launch_kind, do: :review

  @impl true
  def idle_rounds?, do: false

  @impl true
  def prompt(_task, %{prompt: prompt}), do: prompt

  @impl true
  def next(:findings, _ctx), do: {:turn, :repair}
  def next(_outcome, _ctx), do: :tick

  @doc """
  Reviews in `worktree` with `prompt`. `ctx` holds `:config`, `:radius`,
  `:agent` and `:agent_opts`, and optionally `:role` (the model role, `:reviewer` by default), `:pool` (`Lagrange.Loop.Accounts`),
  `:machine` (`{turns dir, lanes}`) and `:library_files`, the count of library files the diff changes. `%{verdict:, findings:, session:, model:, turns:}`
  where `verdict` is `:pass`, `:block` or `:unknown` and `turns` the data of each
  turn's `turn` event.
  """
  @spec review(Path.t(), String.t(), map()) :: map()
  def review(worktree, prompt, ctx),
    do: ask(worktree, prompt, Map.put(ctx, :role, fitting(prompt, ctx)), 2, [])

  @doc """
  The role whose model's window, less its output reserve, holds `prompt` at four bytes a
  token: the context's own, else the configured reviewer or fallback with the widest window.
  """
  @spec fitting(String.t(), map()) :: atom()
  def fitting(prompt, ctx) do
    role = Map.get(ctx, :role) || :reviewer
    room = &room(ctx, &1)

    if room.(role) >= div(byte_size(prompt), 4),
      do: role,
      else: Enum.max_by([role, :reviewer, :fallback], room)
  end

  defp room(ctx, role) do
    entry = Config.model(ctx.config, role, ctx.radius)
    entry[:window] - entry[:max_output]
  end

  defp ask(worktree, prompt, ctx, left, turns) do
    seat = seat(worktree, ctx)
    entry = Turn.entry(__MODULE__, seat, %{})
    budget = ctx.config[:session_tokens]
    result = Turn.run(__MODULE__, seat, %{prompt: prompt, resume: nil}, %{})

    {verdict, turns} =
      case result do
        {:ok, turn} ->
          f = figures(turn, entry, budget, ctx.config)

          v =
            turn.note
            |> verdict(turn.session_id, entry[:model])
            |> Map.put(:denials, denials(turn.events))
            |> read_floor(turn.events, Map.get(ctx, :library_files, 0))
            |> empty(turn.note, f)

          {v, turns ++ [f]}

        {:error, reason} ->
          {failed(reason, entry[:model]), turns}
      end

    cond do
      verdict[:empty] == true and ctx.role != :fallback ->
        ask(worktree, prompt, %{ctx | role: :fallback}, left, turns)

      verdict.verdict == :unknown and left > 1 and not Map.has_key?(verdict, :error) and
          not Map.has_key?(verdict, :empty) ->
        ask(worktree, prompt, ctx, left - 1, turns)

      true ->
        Map.put(verdict, :turns, turns)
    end
  end

  defp failed(reason, model),
    do: %{
      verdict: :unknown,
      findings: [],
      session: nil,
      model: model,
      error: error_text(reason)
    }

  @doc "The words of a turn's error `reason`."
  @spec error_text(term()) :: String.t()
  def error_text({:limited, held}), do: Lagrange.Loop.Settle.limit_ask(held)
  def error_text(text) when is_binary(text), do: text
  def error_text(other), do: inspect(other, limit: 5)

  defp seat(worktree, ctx) do
    %{
      config: ctx.config,
      worktree: worktree,
      radius: ctx.radius,
      role: Map.get(ctx, :role, :reviewer),
      session_entry: nil,
      spent: 0,
      soft: nil,
      launch_id: "review:" <> Path.basename(worktree),
      task_kind: fn -> :review end,
      account: fn request, launch ->
        Accounts.turn(request, &ctx.agent.turn(&1, Agent.opts(ctx.agent_opts, ctx.config)),
          pool: Map.get_lazy(ctx, :pool, fn -> Accounts.pool(nil, ctx.config) end),
          machine: Map.get(ctx, :machine),
          seats: Map.get(ctx, :seats),
          load_reader: Map.get(ctx, :load_reader),
          waiting: fn -> :ok end,
          limit_wait: ctx.config[:limit_wait],
          session_resumes: ctx.config[:session_resumes],
          kind: "reviewer",
          placement: ctx.config[:placement],
          reviewer_apart: ctx.config[:reviewer_apart],
          coder: Map.get(ctx, :coder),
          launch: launch,
          notify: Map.get(ctx, :limit_notify, fn _ -> :ok end)
        )
      end
    }
  end

  defp figures(turn, entry, budget, config) do
    f =
      Stream.figures(
        turn.events,
        Lagrange.Loop.Weights.from(config),
        Lagrange.Loop.Prices.from(config)
      )

    %{
      "task" => "review",
      "kind" => "review",
      "role" => "reviewer",
      "model" => entry[:model],
      "effort" => entry[:effort],
      "session" => turn.session_id,
      "new_session" => true,
      "input" => f.input,
      "cache_creation" => f.cache_creation,
      "cache_write_5m" => f.cache_write_5m,
      "cache_write_1h" => f.cache_write_1h,
      "cache_read" => f.cache_read,
      "output" => f.output,
      "weighted" => f.weighted,
      "calls" => f.calls,
      "first_read" => f.first_read,
      "first_write" => f.first_write,
      "readings" => f.readings,
      "turn_peak" => f.peak,
      "start_context" => f.start_context,
      "budget" => budget,
      "cost_usd" => f.cost_usd,
      "cost" => f.cost,
      "cost_unpriced_tokens" => f.cost_unpriced_tokens,
      "cost_gap" => f.cost_gap,
      "wall_ms" => turn.wall_ms,
      "tool_calls" => f.tool_calls,
      "usage_reported" => f.usage_reported
    }
  end

  defp verdict(%{"verdict" => v, "findings" => findings} = note, session, model)
       when v in ["pass", "block", "unknown"] and is_list(findings) do
    %{
      verdict: String.to_existing_atom(v),
      findings: Enum.map(findings, &finding/1),
      checklist: List.wrap(note["checklist"]),
      unread: List.wrap(note["unread"]),
      session: session,
      model: model
    }
  end

  defp verdict(_note, session, model),
    do: %{verdict: :unknown, findings: [], session: session, model: model}

  # `coding-loop/FR-10143`: a pass on a library diff with fewer reads than library files is unknown.
  defp read_floor(%{verdict: :pass} = v, events, files) when files > 0 do
    reads = events |> Stream.calls() |> Enum.flat_map(& &1.tools) |> Enum.count(&(&1 == "Read"))

    if reads < files,
      do: %{
        v
        | verdict: :unknown,
          findings: [
            finding(%{
              "message" => "read #{reads} files of a diff that changes #{files} library files",
              "fix" => "read each library file the stat lists, then judge",
              "blocking" => false
            })
            | v.findings
          ]
      },
      else: v
  end

  defp read_floor(v, _events, _files), do: v

  defp empty(v, note, figures) do
    if figures["output"] < @empty_output and figures["tool_calls"] == 0 and
         not (is_map(note) and Map.has_key?(note, "verdict")),
       do: Map.put(v, :empty, true),
       else: v
  end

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
      blocking: Map.get(f, "blocking", true),
      severity: f["severity"],
      input: f["input"],
      area: f["area"]
    }
  end
end
