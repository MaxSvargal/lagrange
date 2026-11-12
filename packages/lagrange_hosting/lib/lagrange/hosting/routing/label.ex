defmodule Lagrange.Hosting.Routing.Label do
  @moduledoc """
  The label-to-hostname map, and the shape rule that makes it injective.

  A project holds one label. Each of its environments is addressed at that
  label qualified by the environment's purpose: production takes the label
  bare, staging appends the staging qualifier, and a development environment
  appends a short hexadecimal digest of its own id — the environment's, not
  the project's, since a project digest would be constant across that
  project's previews and collide.

  The shape rule lives here rather than in the allocator because the unique
  index is on `label` alone: it is uniqueness over hostnames only if no two
  distinct labels can produce the same hostname. Both qualified forms are
  trailing, so both bans are trailing:

    * a label may not end with `-<staging qualifier>`, and
    * a label may not end with a hyphen followed by exactly
      `development_hex_length/0` hexadecimal characters.

  With those two shapes refused, the remaining collisions are arithmetic
  impossibilities: two staging or two development hostnames agree only if
  their labels do, and a staging hostname can never equal a development one,
  since `"staging"` is seven characters and the digest is six.

  The cost is accepted, not hidden: a six-character hexadecimal word cannot be
  a label's trailing segment. `facade` is claimable; `my-facade` is not.
  """
  @moduledoc tier: :public

  alias Lagrange.Checksum

  @staging_qualifier "staging"
  @development_hex_length 6

  # A DNS label is 63 characters. Both qualified forms are suffixes -- eight
  # characters for `-staging`, seven for the development digest -- and the walk
  # appends up to one hyphenated word on top of that. 30 leaves room for all
  # three without the qualified form ever being the thing that overflows.
  @max_slug_length 30

  @type purpose :: :production | :staging | :development
  @type refusal :: {:trailing_staging_qualifier, String.t()} | {:trailing_hex, String.t()}

  @doc """
  The qualifier appended to a staging environment's label.

  Exposed so the ban below and the hostname built above read the same string
  rather than two spellings of it.
  """
  @spec staging_qualifier() :: String.t()
  def staging_qualifier, do: @staging_qualifier

  @doc """
  How many hexadecimal characters a development address appends.

  Six: long enough that two previews of one project do not collide in
  practice, short enough that the address stays speakable.
  """
  @spec development_hex_length() :: pos_integer()
  def development_hex_length, do: @development_hex_length

  @doc """
  The hostname's first label for `label` at `purpose`.

  A development environment needs its own id, which is why that clause takes
  one and the other two do not: production and staging are one environment each
  per project by construction, previews are not.
  """
  @spec qualify(String.t(), :production | :staging) :: String.t()
  def qualify(label, :production) when is_binary(label), do: label
  def qualify(label, :staging) when is_binary(label), do: label <> "-" <> @staging_qualifier

  @doc """
  The hostname's first label for a development environment.

  `environment_id` is a UUID; the digest is the first
  `development_hex_length/0` hexadecimal characters of it with the separators
  removed. Deterministic, so an environment answers at the same address across
  restarts, and derived from the id rather than from anything the builder can
  edit.
  """
  @spec qualify_development(String.t(), Ash.UUID.t()) :: String.t()
  def qualify_development(label, environment_id)
      when is_binary(label) and is_binary(environment_id) do
    label <> "-" <> development_hex(environment_id)
  end

  @doc """
  The six hexadecimal characters a development address appends for
  `environment_id`.

  A digest of the id, not a prefix: `Lagrange.Hosting.Environment` has a
  `uuid_v7_primary_key`, and a v7 id opens with a millisecond timestamp, so
  the leading characters are shared by every row created in the same stretch
  of time. SHA-256 gives a uniform digest regardless of that structure. Still
  deterministic in the id alone, so an environment answers at the same
  address across restarts.
  """
  @spec development_hex(Ash.UUID.t()) :: String.t()
  def development_hex(environment_id) when is_binary(environment_id) do
    environment_id
    |> String.downcase()
    |> Checksum.sha256()
    |> binary_part(0, @development_hex_length)
  end

  @doc """
  The label a project's name asks for, or `nil` if the name transliterates to
  nothing.

  Transliterates rather than drops characters: dropping every non-`[a-z0-9]`
  character would map a Cyrillic name to an unreadable placeholder. `nil` is a
  real answer, not an error — a name of emoji alone transliterates to
  nothing, and the allocator's tail covers that case.

  Not guaranteed claimable: a project named `My Facade` asks for `my-facade`,
  which `refusal/1` may refuse. Asking and being granted are different
  questions; the walk resolves the difference.
  """
  @spec from_project_name(String.t()) :: String.t() | nil
  def from_project_name(name) when is_binary(name) do
    case Slug.slugify(name, separator: ?-, truncate: @max_slug_length) do
      nil -> nil
      slug -> with "" <- Lagrange.Slug.hyphenate(slug), do: nil
    end
  end

  @doc """
  Whether `label` may be claimed, on shape alone.

  ⚠️ **Shape alone.** Whether the label is reserved, and whether another project
  already holds it, are separate questions answered by the allocator and by the
  unique index respectively. A `true` here is not permission to claim.
  """
  @spec claimable?(String.t()) :: boolean()
  def claimable?(label) when is_binary(label), do: refusal(label) == :ok

  @doc """
  `:ok`, or why `label` may not be claimed.
  """
  @spec refusal(String.t()) :: :ok | {:error, refusal()}
  def refusal(label) when is_binary(label) do
    cond do
      String.ends_with?(label, "-" <> @staging_qualifier) ->
        {:error, {:trailing_staging_qualifier, "-" <> @staging_qualifier}}

      trailing_hex?(label) ->
        {:error, {:trailing_hex, label}}

      true ->
        :ok
    end
  end

  @doc """
  A sentence for `refusal/1`'s reason, for a caller that has to show one.
  """
  @spec message(refusal()) :: String.t()
  def message({:trailing_staging_qualifier, qualifier}) do
    "must not end with #{qualifier}, which is how a staging address is spelled"
  end

  def message({:trailing_hex, _label}) do
    "must not end with a hyphen and exactly #{@development_hex_length} hexadecimal " <>
      "characters, which is how a development address is spelled"
  end

  # ⚠️ Anchored at the end and length-exact. A label ending in `-deadbeef`
  # (eight) is fine: no development address has that shape, so no collision is
  # possible and refusing it would cost a name for nothing.
  defp trailing_hex?(label) do
    case String.split(label, "-") do
      [_only] ->
        false

      parts ->
        last = List.last(parts)

        String.length(last) == @development_hex_length and
          String.match?(last, ~r/\A[0-9a-f]+\z/)
    end
  end
end
