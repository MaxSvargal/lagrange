defmodule Lagrange.Hosting.Routing.Changes.NormalizeHostname do
  @moduledoc """
  Normalises a hostname to its canonical form, then validates it is DNS-valid.

  This runs as a `change` on the attribute rather than a `validation` beside
  it, so the value that reaches the unique index is already normalised —
  otherwise `Example.COM` and `example.com` would route one public name to two
  tenants.

  Normalising is limited to operations that cannot merge two distinct names:
  case folding, trimming surrounding whitespace, and dropping one trailing dot
  (the DNS root, which `example.com.` and `example.com` both denote). Trimming
  and dot-dropping run to a fixed point, since each can re-expose work for the
  other.
  """
  @moduledoc tier: :public
  use Ash.Resource.Change

  alias Ash.Changeset

  # RFC 1035: 63 octets per label, 253 for the name. Enforced because a name
  # exceeding them cannot be resolved, so accepting one records a registration
  # that can never route.
  @max_label 63
  @max_total 253

  # Rejected for `kind: :derived` addresses only -- see `reserved?/2`. A tenant
  # deriving `admin.<platform>` would hold a hostname the platform's own
  # operators would reasonably read as theirs.
  #
  # ⚠️ The one declaration: the allocator reads it through `reserved_label?/1`,
  # because a second copy would drift silently.
  @reserved ~w(
    www api admin studio app auth login account billing status
    docs blog help support mail cdn assets static frames gallery
    ns ns1 ns2 ns3 ns4
  )

  # The design-frame origin is `frames-<32 hex>.<base>` and is answered for
  # without a registration row, so a tenant holding any `frames-…` label would
  # be claiming out of a namespace that is parsed rather than looked up. The
  # exact word above covers `frames`; this covers everything under it.
  @frame_label_prefix "frames-"

  @impl true
  def change(changeset, _opts, _context) do
    case Changeset.get_attribute(changeset, :hostname) do
      nil ->
        changeset

      hostname when is_binary(hostname) ->
        apply_normalised(changeset, hostname)

      other ->
        Changeset.add_error(changeset,
          field: :hostname,
          message: "must be a string, got: #{inspect(other)}"
        )
    end
  end

  defp apply_normalised(changeset, hostname) do
    normalised = normalize(hostname)
    kind = Changeset.get_attribute(changeset, :kind)

    case validate(normalised, kind) do
      :ok ->
        Changeset.force_change_attribute(changeset, :hostname, normalised)

      {:error, message} ->
        Changeset.add_error(changeset, field: :hostname, message: message)
    end
  end

  @doc """
  The canonical form of a hostname.

  Idempotent by construction: every operation here is a fixed point after one
  application.
  """
  @spec normalize(String.t()) :: String.t()
  def normalize(hostname) when is_binary(hostname) do
    hostname |> String.downcase() |> strip_edges()
  end

  # Applied to a fixed point rather than in a fixed sequence.
  #
  # ⚠️ Trimming and dropping the root dot re-expose each other (`". . "`), so any
  # fixed pipeline stops one step short for some input.
  #
  # Terminates: every iteration that changes anything removes a character.
  defp strip_edges(value) do
    stripped = value |> String.trim() |> String.trim_trailing(".")

    if stripped == value, do: stripped, else: strip_edges(stripped)
  end

  @doc """
  Whether a normalised hostname is usable as a public DNS name.

  Returns `:ok` or `{:error, message}`. Separated from `change/3` so the same
  rules are callable from a plain test without building a changeset.
  """
  @spec validate(String.t(), atom()) :: :ok | {:error, String.t()}
  def validate(hostname, kind \\ nil)

  def validate("", _kind), do: {:error, "must not be empty"}

  def validate(hostname, kind) when is_binary(hostname) do
    labels = String.split(hostname, ".")

    cond do
      String.length(hostname) > @max_total ->
        {:error, "must be at most #{@max_total} characters (got #{String.length(hostname)})"}

      labels == [] or Enum.any?(labels, &(&1 == "")) ->
        {:error, "must not contain an empty label"}

      Enum.any?(labels, &(String.length(&1) > @max_label)) ->
        {:error, "each label must be at most #{@max_label} characters"}

      Enum.any?(labels, &(not valid_label?(&1))) ->
        {:error,
         "labels may contain only a-z, 0-9 and hyphens, and may not start or end with one"}

      reserved?(labels, kind) ->
        {:error, "uses a reserved label (#{Enum.join(@reserved, ", ")})"}

      true ->
        :ok
    end
  end

  defp valid_label?(label) do
    Regex.match?(~r/\A[a-z0-9]([a-z0-9-]*[a-z0-9])?\z/, label)
  end

  # Only for platform-derived addresses: a tenant's own domain may be
  # `www.their-company.com`.
  #
  # ⚠️ Membership only, not `reserved_label?/1`: the design-frame origin is a
  # `:derived` `frames-<32 hex>` name, and banning the prefix here would make
  # `Lagrange.Hosting.Routing.Derive.frame_hostname/2` refuse its own output.
  defp reserved?(labels, :derived), do: List.first(labels) in @reserved
  defp reserved?(_labels, _kind), do: false

  @doc """
  The reserved labels, for a caller that has to show them.

  Exposed so the allocator's refusal and this module's are the same refusal.
  Read it; do not copy it.
  """
  @spec reserved_labels() :: [String.t()]
  def reserved_labels, do: @reserved

  @doc """
  Whether `label` is one the platform keeps for itself.

  ⚠️ Not plain membership: the design-frame namespace is a *prefix*, and a
  hostname under it is answered for by parsing rather than by a registration, so
  a tenant holding one would be claiming an address nothing looks up.
  """
  @spec reserved_label?(String.t() | nil) :: boolean()
  def reserved_label?(nil), do: false

  def reserved_label?(label) when is_binary(label) do
    label in @reserved or String.starts_with?(label, @frame_label_prefix)
  end
end
