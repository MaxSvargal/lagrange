defmodule Lagrange.Loop.Invariants do
  @moduledoc """
  The invariant checker of the loop host (`coding-loop/FR-1956`): the
  collector's heartbeat, the person channel an unread alert reaches, and the
  checks, bounds and heals of design D2. Its state between passes is one
  settings row, `invariants:<repo>`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.Setting

  @heartbeat_s 600
  @unread_s 30 * 60
  @read "inbox_read:"
  @state "invariants:"

  @type finding :: %{
          required(:key) => String.t(),
          required(:cause) => String.t(),
          required(:evidence) => String.t(),
          required(:act) => String.t(),
          optional(:person) => true
        }

  @doc "Records that the inbox of `root`'s repository was read at `at`."
  @spec read!(Path.t(), DateTime.t()) :: :ok
  def read!(root, at \\ DateTime.utc_now()) do
    Ash.create!(Setting, %{key: @read <> Repository.name(root), value: DateTime.to_iso8601(at)},
      action: :put
    )

    :ok
  end

  @doc "The last inbox read of the repository `repo`, or `nil`."
  @spec last_read(String.t()) :: DateTime.t() | nil
  def last_read(repo) do
    with %{value: value} <- setting(@read <> repo),
         {:ok, at, _} <- DateTime.from_iso8601(value) do
      at
    else
      _ -> nil
    end
  end

  @doc """
  The person alert of a heartbeat at `path` older than 10 minutes at `now`,
  or of none. The file holds the Unix time it was written; an unreadable
  time falls back to the file's mtime.
  """
  @spec heartbeat(Path.t(), String.t(), DateTime.t()) :: [finding()]
  def heartbeat(path, host, now) do
    case written(path) do
      nil ->
        [beat(host, path, "#{host} has no heartbeat at #{path}")]

      at ->
        age = DateTime.diff(now, at)

        if age > @heartbeat_s,
          do: [beat(host, path, "the heartbeat of #{host} is #{div(age, 60)} min old")],
          else: []
    end
  end

  defp beat(host, path, cause) do
    %{
      key: "heartbeat:" <> host,
      cause: cause <> ", over the bound of #{div(@heartbeat_s, 60)} min",
      evidence: path,
      act: "read `systemctl status lagrange-health.timer` on #{host} and start it again",
      person: true
    }
  end

  defp written(path) do
    with {:ok, text} <- File.read(path),
         {epoch, _} <- Integer.parse(String.trim(text)),
         {:ok, at} <- DateTime.from_unix(epoch) do
      at
    else
      _ ->
        case File.stat(path, time: :posix) do
          {:ok, %{mtime: mtime}} -> DateTime.from_unix!(mtime)
          _ -> nil
        end
    end
  end

  @doc """
  Writes to the person channel `channel` each open alert of `repo` raised
  30 minutes or more before `now` that no inbox read returned since it was
  raised, once per item, and each finding marked `person` among `opened`.
  The keys written.
  """
  @spec route(String.t(), [finding()], DateTime.t(), (String.t() -> term())) :: [String.t()]
  def route(repo, opened, now, channel) do
    direct = for f <- opened, f[:person], do: send_person(channel, f.key, f.cause, f.evidence)
    read = last_read(repo)

    unread =
      for item <- Inbox.rows(repo),
          item.kind == "alert",
          is_nil(item.data["person_at"]),
          DateTime.diff(now, item.inserted_at) >= @unread_s,
          read == nil or DateTime.before?(read, item.inserted_at) do
        Ash.update!(
          item,
          %{data: Map.put(item.data, "person_at", DateTime.to_iso8601(now))},
          action: :fold
        )

        send_person(
          channel,
          item.key,
          "unread for #{div(DateTime.diff(now, item.inserted_at), 60)} min: #{item.reason}",
          item.evidence
        )
      end

    direct ++ unread
  end

  defp send_person(channel, key, cause, evidence) do
    channel.("#{key}: #{cause} (#{evidence})")
    key
  end

  @doc """
  The person channel: the command `LAGRANGE_ALERT_COMMAND` names, given the
  message on its standard input, else a line appended to `person.txt` in
  `dir`.
  """
  @spec channel(Path.t() | nil) :: (String.t() -> :ok)
  def channel(dir) do
    case Lagrange.Env.get("LAGRANGE_ALERT_COMMAND") do
      cmd when is_binary(cmd) and cmd != "" -> &command(cmd, &1)
      _ -> &append(Path.join(dir || System.tmp_dir!(), "person.txt"), &1)
    end
  end

  defp command(cmd, message) do
    file = Path.join(System.tmp_dir!(), "loop-person-#{System.unique_integer([:positive])}.txt")
    File.write!(file, message <> "\n")

    System.cmd("sh", ["-c", "( #{cmd} ) < \"$LOOP_PERSON_INPUT\""],
      env: [{"LOOP_PERSON_INPUT", file}],
      stderr_to_stdout: true
    )

    File.rm(file)
    :ok
  end

  defp append(path, message) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "#{DateTime.to_iso8601(DateTime.utc_now())}\t#{message}\n", [:append])
    :ok
  end

  @doc "The checker's state of `repo` between passes."
  @spec state(String.t()) :: map()
  def state(repo) do
    case setting(@state <> repo) do
      %{value: value} -> JSON.decode!(value)
      nil -> %{}
    end
  end

  @doc "Replaces the checker's state of `repo`."
  @spec put_state(String.t(), map()) :: :ok
  def put_state(repo, state) do
    Ash.create!(Setting, %{key: @state <> repo, value: JSON.encode!(state)}, action: :put)
    :ok
  end

  defp setting(key), do: Setting |> Ash.Query.filter(key == ^key) |> Ash.read_one!()
end
