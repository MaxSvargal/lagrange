defmodule Gatehouse.Person.Queue do
  @moduledoc """
  The person-step queue (`coding-loop/FR-686`, `coding-loop/FR-687`): a
  directory a person reads with `ls`, at `LAGRANGE_PERSON_QUEUE`, else
  `~/.local/state/lagrange/person-queue`.

      pending/NAME                 added, waiting for approval
      approved/SEQ-NAME            approved, with approved/SEQ-NAME.approved
      done/SEQ-NAME/               runbook, approved, state, exit, output.log, started, ended
      refused/SEQ-NAME/            runbook, reason

  SEQ is six digits, one more than the highest in `approved/`, `done/` and
  `refused/`. The marker holds `sha256: HEX`, `by: ACTOR` and `at: ISO8601`.
  Approval refuses the actors `agent` and `runner` (design D6, with its
  limit: one account, so the marker stops an edit after approval and an
  agent that uses the command, not a hostile process).
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Actor, Config}

  @dirs ~w(pending approved done refused)

  @doc "The queue's root directory."
  @spec root() :: Path.t()
  def root do
    case Config.env("LAGRANGE_PERSON_QUEUE") do
      dir when is_binary(dir) and dir != "" -> Path.expand(dir)
      _ -> Path.join(System.user_home!(), ".local/state/lagrange/person-queue")
    end
  end

  @doc "The directory `name` (#{Enum.join(@dirs, ", ")}) under the root."
  @spec dir(String.t()) :: Path.t()
  def dir(name) when name in @dirs, do: Path.join(root(), name)

  @doc "Copies the runbook at `path` into `pending/` under its file name."
  @spec add(Path.t()) :: {:ok, Path.t()} | {:error, String.t()}
  def add(path) do
    name = Path.basename(path)
    target = Path.join(dir("pending"), name)

    cond do
      not File.regular?(path) ->
        {:error, "#{path} is not a file"}

      not name?(name) ->
        {:error, "#{name}: a name is letters, digits, `_`, `.` and `-`"}

      File.exists?(target) ->
        {:error, "#{target} is already pending"}

      true ->
        File.mkdir_p!(dir("pending"))
        File.cp!(path, target)
        {:ok, target}
    end
  end

  @doc """
  Approves the pending runbook `name` as the actor `GATEHOUSE_ACTOR` names:
  writes its marker, then moves it into `approved/` under the next SEQ.
  """
  @spec approve(String.t()) :: {:ok, Path.t()} | {:error, String.t()}
  def approve(name) do
    raw = Config.env("GATEHOUSE_ACTOR")
    pending = Path.join(dir("pending"), name)

    cond do
      Actor.parse(raw) in [:agent, :runner] ->
        {:error, "an #{raw} may not approve a person step; #{name} stays pending"}

      not name?(name) or not File.regular?(pending) ->
        {:error, "no pending runbook #{name} in #{dir("pending")}"}

      true ->
        File.mkdir_p!(dir("approved"))
        item = Path.join(dir("approved"), seq(next_seq()) <> "-" <> name)

        File.write!(item <> ".approved", """
        sha256: #{digest(pending)}
        by: #{if raw in [nil, ""], do: "person", else: raw}
        at: #{DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()}
        """)

        case File.rename(pending, item) do
          :ok ->
            {:ok, item}

          {:error, reason} ->
            File.rm(item <> ".approved")
            {:error, "#{pending}: #{:file.format_error(reason)}"}
        end
    end
  end

  @doc "Each item as `{dir, name, state}`, in directory then name order."
  @spec status() :: [{String.t(), String.t(), String.t()}]
  def status do
    for d <- @dirs, name <- entries(d) do
      {d, name, state(d, name)}
    end
  end

  defp state("pending", _name), do: "pending"

  defp state("approved", name) do
    if File.exists?(Path.join(dir("approved"), name <> ".approved")),
      do: "approved",
      else: "unapproved"
  end

  defp state("done", name) do
    item = Path.join(dir("done"), name)
    state = read(Path.join(item, "state")) || "unknown"

    case read(Path.join(item, "exit")) do
      nil -> state
      exit -> "#{state}, exit #{exit}"
    end
  end

  defp state("refused", name),
    do: "refused: " <> (read(Path.join([dir("refused"), name, "reason"])) || "no reason")

  @doc false
  @spec entries(String.t()) :: [String.t()]
  def entries(d) do
    case File.ls(dir(d)) do
      {:ok, names} -> names |> Enum.reject(&String.ends_with?(&1, ".approved")) |> Enum.sort()
      _ -> []
    end
  end

  @doc "The sha256 of the file at `path`, lowercase hex."
  @spec digest(Path.t()) :: String.t()
  def digest(path), do: :crypto.hash(:sha256, File.read!(path)) |> Base.encode16(case: :lower)

  @doc false
  @spec read(Path.t()) :: String.t() | nil
  def read(path) do
    case File.read(path) do
      {:ok, text} -> String.trim(text)
      _ -> nil
    end
  end

  defp next_seq do
    ~w(approved done refused)
    |> Enum.flat_map(&entries/1)
    |> Enum.flat_map(fn name ->
      case Integer.parse(name) do
        {n, "-" <> _} -> [n]
        _ -> []
      end
    end)
    |> Enum.max(fn -> 0 end)
    |> Kernel.+(1)
  end

  defp seq(n), do: n |> Integer.to_string() |> String.pad_leading(6, "0")

  defp name?(name), do: name =~ ~r/\A[A-Za-z0-9_][A-Za-z0-9_.-]*\z/
end
