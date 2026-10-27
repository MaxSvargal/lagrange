defmodule Lagrange.Repo.Migrations.RepairMalformedTenantNames do
  @moduledoc """
  Repairs `tenants.name` values that the rule added in round two made illegal
  (017 `FR-054`).

  ## The half of the last change that was never written

  ⚠️ **`FR-054`'s amendment of 2026-08-21 names this omission directly.** A rule
  was added that no stored name may contain control, formatting or line/paragraph
  separator characters, may be whitespace-only, or may exceed 120 characters.
  Every row written before it is unvalidated, and the requirement's own
  measurements record such rows being created — a 100,000-character name, a
  `U+2028`, a name of three spaces.

  > A new constraint on stored data MUST state the disposition of rows that
  > violate it — migrated, quarantined, or explicitly tolerated.

  ⚠️ The previous round wrote a backfill for `created_by_id` on the stated
  argument that *"every developer and CI database that has run the previous
  implementation does hold such rows"*, and wrote none for the names it had just
  made illegal in the same commit. The reasoning was available and was applied
  to one of the two changes.

  **The disposition here is: migrated.** Not quarantined, because the platform
  has nowhere to put a quarantined tenant and the row is a live organization
  somebody may be working in. Not tolerated, because a tolerated malformed name
  is a name that renders as another name on the organization chooser, which is
  the spoofing surface `FR-054` exists to close.

  ## What "repair" means, exactly

  For each row, in this order:

    1. ⚠️ If the stored bytes are not valid UTF-8, skip straight to step 4.
       Nothing below this line can run on them: `String.replace/3` with a
       `\\p{...}` pattern raises `ArgumentError` on invalid UTF-8, and this
       reads the column as raw bytes rather than through a type that would have
       rejected them. A migration that crashes on the worst row in the table is
       a migration that has not been written.
    2. Remove every `Cc`, `Cf`, `Zl` and `Zp` character — the invisible ones. A
       person looking at the row sees no difference, which is the point: they
       were never able to see them in the first place.
    3. Trim the ends, truncate to 120 characters, and trim again in case
       truncation exposed a trailing space.
    4. If nothing is left — a name that was only whitespace, only invisible
       characters, or not text at all — substitute
       `organization-<last 12 hex digits of the id>`. Inventing a name is
       unpleasant and it is the least bad option available: the column is
       `NOT NULL`, the alternative is a row that cannot be read back, and an
       operator who sees `organization-90ce278556a3` on the chooser can find
       exactly that row.

       ⚠️ **The last twelve and not the first eight**, which is what this
       migration was first written with. Ids here are `Ash.Type.UUIDv7`, whose
       leading bits are a millisecond timestamp: MEASURED, six rows created in
       one run of the suite produced six placeholders all reading
       `organization-01a02438`. A placeholder that does not distinguish is
       worse than no placeholder, because the collision loop below then renames
       them `-2`, `-3`, `-4` and the operator has a chooser full of near
       identical names and no route from any of them to a row. The final group
       of the canonical UUID is the random tail, and it is the group a person
       reading `01a02438-…-90ce278556a3` can match by eye.
    5. If the repaired name collides with one already in use, append `-2`, `-3`
       … until it does not. `unique_name` is a real index and two rows that
       differed only by an invisible character now differ by nothing.

  ⚠️ **The rule is written out here rather than called from
  `Lagrange.Tenancy.TenantName`.** A migration must mean the same thing in five
  years as it meant when it ran; a migration that calls into application code
  changes meaning whenever that code does, and then no longer matches the
  database it produced. ⚠️ Copying it is not free, and step 1 is the bill: the
  frozen copy was taken with `TenantName`'s `String.valid?/1` guard left behind,
  so the copy was not the rule. It is checked here in the same position the
  original checks it — first, before anything looks at the characters.

  ## Reversibility

  Irreversible, and honestly so: the characters removed are gone and no record
  of the original is kept. Keeping one would mean a second table holding exactly
  the strings this migration exists to stop storing.
  """
  use Ecto.Migration

  require Logger

  # ⚠️ A frozen copy of `Lagrange.Tenancy.TenantName`'s rule as of 2026-08-21. See
  # the moduledoc for why it is a copy.
  @forbidden ~r/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u
  @max_length 120

  def up do
    {:ok, %{rows: rows}} = repo().query("SELECT id, name FROM tenants ORDER BY inserted_at", [])

    taken = MapSet.new(rows, fn [_id, name] -> name end)

    Enum.reduce(rows, taken, fn [id, name], taken ->
      case repaired(name, id, taken) do
        :well_formed ->
          taken

        {:repaired, repaired} ->
          repo().query!("UPDATE tenants SET name = $1 WHERE id = $2", [repaired, id])

          Logger.warning(fn ->
            "017 FR-054: repaired tenant name #{inspect(name)} -> #{inspect(repaired)}"
          end)

          taken |> MapSet.delete(name) |> MapSet.put(repaired)
      end
    end)

    :ok
  end

  def down, do: :ok

  defp repaired(name, id, taken) do
    cleaned = cleaned(name, id)

    if cleaned == name do
      :well_formed
    else
      {:repaired, deduplicated(cleaned, MapSet.delete(taken, name))}
    end
  end

  # ⚠️ First, and for the reason `Lagrange.Tenancy.TenantName` checks it first:
  # every line below assumes text. `String.replace/3` with the `u`-flagged
  # pattern above raises `ArgumentError` on invalid UTF-8, and this reads the
  # column with `repo().query`, which hands back whatever bytes are in it.
  defp cleaned(name, id) when is_binary(name) do
    if String.valid?(name) do
      name
      |> String.replace(@forbidden, "")
      |> String.trim()
      |> String.slice(0, @max_length)
      |> String.trim()
      |> placeholder_if_empty(id)
    else
      placeholder(id)
    end
  end

  defp placeholder_if_empty("", id), do: placeholder(id)
  defp placeholder_if_empty(name, _id), do: name

  # The final group of the canonical UUID -- see step 4 in the moduledoc for why
  # it is the tail and not the head.
  defp placeholder(id), do: "organization-" <> tail(id)

  # A `uuid` column arrives from `repo().query` as sixteen raw bytes; the string
  # clause is here because a repository that configures Postgrex otherwise still
  # has to produce a name, and a `FunctionClauseError` in a migration is the
  # failure mode this file is about.
  defp tail(id) when is_binary(id) and byte_size(id) == 16 do
    hex = Base.encode16(id, case: :lower)
    binary_part(hex, byte_size(hex) - 12, 12)
  end

  defp tail(id) when is_binary(id) do
    id |> String.replace("-", "") |> String.slice(-12..-1//1)
  end

  defp deduplicated(name, taken), do: deduplicated(name, taken, 1)

  defp deduplicated(name, taken, attempt) do
    candidate = if attempt == 1, do: name, else: suffixed(name, attempt)

    if MapSet.member?(taken, candidate) do
      deduplicated(name, taken, attempt + 1)
    else
      candidate
    end
  end

  defp suffixed(name, attempt) do
    suffix = "-#{attempt}"
    room = @max_length - String.length(suffix)

    String.slice(name, 0, room) <> suffix
  end
end
