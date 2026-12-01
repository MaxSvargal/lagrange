defmodule Lagrange.ModelAccess.Cli.CodexAuth do
  @moduledoc """
  The host's ChatGPT sign-in for the `codex_cli` kind (`model-access/FR-079`):
  the file `CODEX_AUTH_FILE` names, copied into each launch's `CODEX_HOME`
  and written back when the child left a copy refreshed after the host's.

  The write-back is a compare-and-rename under a `:global` lock named by the
  host file's path. A launch whose copy is older than the CLI's refresh age
  holds that lock for its whole run, so one launch refreshes and the others
  read its result.
  """
  @moduledoc tier: :internal

  alias Lagrange.ModelAccess.Backend
  alias Lagrange.ModelAccess.Backend.Availability

  @variable "CODEX_AUTH_FILE"

  @refresh_age_ms 8 * 24 * 60 * 60 * 1000

  @doc "The host sign-in file, or `nil` when `CODEX_AUTH_FILE` is unset."
  @spec host_file((String.t() -> String.t() | nil)) :: String.t() | nil
  def host_file(getenv \\ &Lagrange.ModelAccess.Credentials.get/1) do
    case getenv.(@variable) do
      path when is_binary(path) and path != "" -> path
      _unset -> nil
    end
  end

  @doc "Whether a Codex launch begun now would find a readable sign-in."
  @spec availability((String.t() -> String.t() | nil)) :: Availability.t()
  def availability(getenv \\ &Lagrange.ModelAccess.Credentials.get/1) do
    case read(host_file(getenv)) do
      {:ok, _content} ->
        Backend.available(Lagrange.ModelAccess.Cli.Codex)

      {:error, detail} ->
        Backend.unavailable(Lagrange.ModelAccess.Cli.Codex, :unauthenticated, detail)
    end
  end

  @doc "The sign-in file's content, checked to be a JSON object."
  @spec read(String.t() | nil) :: {:ok, binary()} | {:error, String.t()}
  def read(nil),
    do: {:error, "#{@variable} is unset: this host holds no ChatGPT sign-in for codex"}

  def read(path) do
    with {:ok, content} <- File.read(path),
         {:ok, %{}} <- Jason.decode(content) do
      {:ok, content}
    else
      {:error, reason} when is_atom(reason) ->
        {:error, "the sign-in file #{@variable} names cannot be read (#{reason})"}

      _not_an_object ->
        {:error, "the sign-in file #{@variable} names is not a codex auth.json"}
    end
  end

  @doc """
  Runs `fun` (one launch whose child holds its copy at `copy`), then writes
  the copy back to `host` if the child refreshed it, whatever `fun` did.
  `content` is the host file's content the copy was made from.
  """
  @spec around(String.t(), String.t(), binary(), (-> result)) :: result when result: term()
  def around(host, copy, content, fun) do
    if stale?(content) do
      locked(host, fn ->
        try do
          fun.()
        after
          write_back_held(host, copy)
        end
      end)
    else
      try do
        fun.()
      after
        write_back(host, copy)
      end
    end
  end

  @doc "Writes `copy` over `host` when its `last_refresh` is later, under the host's lock."
  @spec write_back(String.t(), String.t()) :: :ok
  def write_back(host, copy), do: locked(host, fn -> write_back_held(host, copy) end)

  defp write_back_held(host, copy) do
    with {:ok, refreshed} <- File.read(copy),
         {:ok, copied_at} <- last_refresh(refreshed),
         true <- newer?(copied_at, host) do
      temp = "#{host}.#{System.unique_integer([:positive])}.tmp"
      File.write!(temp, refreshed)
      File.chmod!(temp, 0o600)
      File.rename!(temp, host)
    end

    :ok
  end

  defp newer?(copied_at, host) do
    with {:ok, held} <- File.read(host),
         {:ok, held_at} <- last_refresh(held) do
      DateTime.compare(copied_at, held_at) == :gt
    else
      _unreadable -> true
    end
  end

  defp locked(host, fun) do
    :global.trans(
      {{__MODULE__, Path.expand(host)}, self()},
      fun,
      [node() | Node.list()],
      :infinity
    )
  end

  defp stale?(content) do
    case last_refresh(content) do
      {:ok, at} -> DateTime.diff(DateTime.utc_now(), at, :millisecond) >= @refresh_age_ms
      :error -> true
    end
  end

  defp last_refresh(content) do
    with {:ok, %{"last_refresh" => at}} when is_binary(at) <- Jason.decode(content),
         {:ok, at, _offset} <- DateTime.from_iso8601(at) do
      {:ok, at}
    else
      _none -> :error
    end
  end

  @doc "The sign-in's token values as `{name, value}` pairs, for `Cli.Redact`."
  @spec secrets(binary() | nil) :: [{String.t(), String.t()}]
  def secrets(content) when is_binary(content) do
    case Jason.decode(content) do
      {:ok, %{} = auth} ->
        tokens =
          for {name, value} <- Map.get(auth, "tokens") || %{}, is_binary(value), do: {name, value}

        case Map.get(auth, "OPENAI_API_KEY") do
          key when is_binary(key) -> [{"OPENAI_API_KEY", key} | tokens]
          _none -> tokens
        end

      _other ->
        []
    end
  end

  def secrets(_none), do: []
end
