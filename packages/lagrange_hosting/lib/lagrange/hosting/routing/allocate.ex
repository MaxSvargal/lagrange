defmodule Lagrange.Hosting.Routing.Allocate do
  @moduledoc """
  Chooses the label a project holds.

  ## The walk

  In order:

    1. `<slug>` — what the project's name asks for;
    2. `<slug>-<word>`, for words from `Lagrange.Hosting.Routing.PostfixWords` in an order
       seeded by the project id, bounded to `postfix_attempts/0` tries;
    3. `<slug>-<8 hexadecimal characters of the project id>` — the tail.

  The tail cannot already be held: the project id is unique, so no other
  project can produce the same eight characters. That makes the walk total —
  it always terminates with an answer, never an error every caller would have
  to handle.

  Correctness rests on the unique index, not on the lookup: a claim the index
  refuses continues the walk rather than raising.
  """
  @moduledoc tier: :public

  alias Lagrange.Checksum
  alias Lagrange.Hosting.Routing.Changes.NormalizeHostname
  alias Lagrange.Hosting.Routing.Label
  alias Lagrange.Hosting.Routing.PostfixWords

  @postfix_attempts 12

  # ⚠️ Eight, not six: `Lagrange.Hosting.Routing.Label` bans a six-hex tail.
  @tail_hex_length 8

  @filler "x"

  @doc """
  How many postfixed candidates the walk tries before falling to the tail.
  """
  @spec postfix_attempts() :: pos_integer()
  def postfix_attempts, do: @postfix_attempts

  @doc """
  The candidates for `project_name` under `project_id`, in the order they are
  tried.

  The list is never empty, and its last element is always claimable. A
  candidate that is reserved or malformed is dropped here, not refused later —
  a project named `API` asks for `api`, which the platform holds, and dropping
  it here is what lets that project walk on to `api-amber` instead of ending
  with no address. Whether a candidate is already *taken* is not checked here;
  that's the index's answer, continued in `walk/4`.
  """
  @spec candidates(String.t(), Ash.UUID.t()) :: [String.t()]
  def candidates(project_name, project_id) do
    slug = slug(project_name)

    ([slug] ++ postfixed(slug, project_id) ++ [tail(slug, project_id)])
    |> Enum.filter(&claimable_and_free?/1)
    |> Enum.uniq()
  end

  defp claimable_and_free?(candidate) do
    Label.claimable?(candidate) and not NormalizeHostname.reserved_label?(candidate)
  end

  @doc """
  The last candidate — the one that cannot already be held.

  Public so callers can name what the walk ends at without reproducing it.
  """
  @spec tail(String.t(), Ash.UUID.t()) :: String.t()
  def tail(slug_or_name, project_id) do
    candidate = slug(slug_or_name) <> "-" <> short_id(project_id)

    if NormalizeHostname.reserved_label?(candidate),
      do: @filler <> "-" <> short_id(project_id),
      else: candidate
  end

  @doc """
  The label a project holds, claiming one if it holds none.

  Returns the claimed label. The walk ends at the tail, so an error here is a
  database failure rather than a namespace that ran out of names.

  Allocated once: a project that already holds a label is handed it back
  without a walk, so a renamed project keeps the label its old name asked for.
  """
  @spec allocate(map(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def allocate(project, opts \\ [])

  def allocate(%{id: project_id, name: name, tenant_id: tenant_id}, opts) do
    case held(project_id, opts) do
      {:ok, label} -> {:ok, label}
      :none -> walk(candidates(name, project_id), project_id, tenant_id, opts)
    end
  end

  def allocate(other, _opts), do: {:error, {:not_a_project, other}}

  # ⚠️ `walk/4` reads back through here when a claim is refused, so two racing
  # allocations for one project both return the one label.
  defp held(project_id, opts) do
    case Lagrange.Hosting.Routing.project_label(project_id, Keyword.put(opts, :authorize?, false)) do
      {:ok, %{label: label}} -> {:ok, label}
      _other -> :none
    end
  end

  defp walk([], _project_id, _tenant_id, _opts), do: {:error, :no_candidate}

  defp walk([candidate | rest], project_id, tenant_id, opts) do
    params = %{project_id: project_id, label: candidate, tenant_id: tenant_id}

    case Lagrange.Hosting.Routing.claim_project_label(
           params,
           Keyword.put(opts, :authorize?, false)
         ) do
      {:ok, %{label: label}} ->
        {:ok, label}

      {:error, reason} ->
        # ⚠️ Checked before walking on: a concurrent allocation for this project may have
        # won `one_label_per_project`, and every candidate would be refused for it.
        case held(project_id, opts) do
          {:ok, label} -> {:ok, label}
          :none when rest != [] -> walk(rest, project_id, tenant_id, opts)
          :none -> {:error, {:allocation_failed, reason}}
        end
    end
  end

  defp slug(name) when is_binary(name), do: Label.from_project_name(name) || @filler
  defp slug(nil), do: @filler

  defp postfixed(slug, project_id) do
    PostfixWords.words()
    |> Enum.sort_by(&:erlang.phash2({project_id, &1}))
    |> Enum.take(@postfix_attempts)
    |> Enum.map(&(slug <> "-" <> &1))
  end

  # ⚠️ A digest, not a prefix: a `uuid_v7_primary_key` opens with a timestamp, so a
  # prefix collides for same-named projects created minutes apart.
  defp short_id(project_id) do
    project_id
    |> to_string()
    |> String.downcase()
    |> Checksum.sha256()
    |> binary_part(0, @tail_hex_length)
  end
end
