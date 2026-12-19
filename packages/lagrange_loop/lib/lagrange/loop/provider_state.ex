defmodule Lagrange.Loop.ProviderState do
  @moduledoc """
  What a person or the orchestrator set on one provider of a host profile
  (`coding-loop/FR-186`, `coding-loop/FR-190`, design D5 and D9): its lanes
  (`limits PROVIDER N`, `tune PROVIDER.lanes N`) and a pause by hand
  (`pause --provider P`, `resume --provider P`). Each provider keeps one
  file, `<root>/providers/<name>.json`, read by every loop of the profile.
  A lowered lane count binds only new turns: a running turn keeps its slot.
  """
  @moduledoc tier: :internal

  @type state :: %{optional(String.t()) => term()}

  @doc "The provider's set state (`lanes`, `paused_by`, `paused_at`, `reason`), `%{}` when none."
  @spec read(Path.t() | nil, String.t()) :: state()
  def read(nil, _name), do: %{}

  def read(root, name) do
    with {:ok, text} <- File.read(path(root, name)),
         {:ok, %{} = state} <- JSON.decode(text) do
      state
    else
      _ -> %{}
    end
  end

  @doc "The provider's lanes: the set count, else the profile's `lanes`."
  @spec lanes(Path.t() | nil, %{name: String.t(), lanes: pos_integer() | nil}) ::
          non_neg_integer()
  def lanes(root, p), do: read(root, p.name)["lanes"] || p.lanes || 1

  @doc """
  Sets the provider's lanes to `n`, refused past its `lanes_max` (the
  profile's `lanes` when it names none): widening the bound is the person's
  edit of the host profile (`coding-loop/FR-190/S3`).
  """
  @spec set_lanes(Path.t(), map(), integer(), String.t()) :: :ok | {:error, String.t()}
  def set_lanes(root, p, n, by) when is_integer(n) do
    max = p[:lanes_max] || p.lanes || 1

    cond do
      n < 0 ->
        {:error, "#{p.name}.lanes takes a count of 0 or more, not #{n}"}

      n > max ->
        {:error,
         "#{p.name}.lanes #{n} is past its lanes_max #{max}; widening it is the person's edit of the host profile"}

      true ->
        write(root, p.name, Map.merge(read(root, p.name), %{"lanes" => n, "lanes_by" => by}))
    end
  end

  @doc "Pauses the provider by hand: no new turn starts on it until `resume/2`."
  @spec pause(Path.t(), String.t(), String.t(), String.t() | nil) :: :ok
  def pause(root, name, by, reason \\ nil) do
    at = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()

    write(
      root,
      name,
      Map.merge(read(root, name), %{"paused_by" => by, "paused_at" => at, "reason" => reason})
    )
  end

  @doc "Lifts a pause by hand."
  @spec resume(Path.t(), String.t()) :: :ok
  def resume(root, name),
    do: write(root, name, Map.drop(read(root, name), ["paused_by", "paused_at", "reason"]))

  @doc "The setter of the provider's pause, or `nil`."
  @spec paused(Path.t() | nil, String.t()) :: String.t() | nil
  def paused(root, name), do: read(root, name)["paused_by"]

  defp write(root, name, state) do
    file = path(root, name)
    File.mkdir_p!(Path.dirname(file))
    tmp = file <> ".#{System.unique_integer([:positive])}"
    File.write!(tmp, JSON.encode!(state))
    File.rename!(tmp, file)
  end

  defp path(root, name) do
    unless name =~ ~r/\A[A-Za-z0-9._-]+\z/ and name not in [".", ".."],
      do: raise(ArgumentError, "not a provider name: #{inspect(name)}")

    Path.join([root, "providers", name <> ".json"])
  end
end
