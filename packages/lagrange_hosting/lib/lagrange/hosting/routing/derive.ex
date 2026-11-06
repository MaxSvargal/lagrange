defmodule Lagrange.Hosting.Routing.Derive do
  @moduledoc """
  The design-frame origin, and the base domain every derived name sits on.

  An environment's platform address is never computed here from tenant,
  project and environment names: `Lagrange.Hosting.Routing.Address` owns that, with an
  allocator that writes and a reader that returns the stored hostname.
  Recomputing it would produce a plausible but wrong hostname.

  `frame_hostname/2` is a different thing: it derives the origin a tenant's
  design frames are served from, as a pure function of the tenant id alone —
  no database read, no registration row. It uses the whole id rather than a
  truncation, since a frame hostname has no row and no unique index behind it
  to catch a collision.

  `tenant_id_from_frame_hostname/2` is its inverse, and parses rather than
  prefix-matches, so an environment address belonging to a project named
  `frames` isn't mistaken for one.

  `base_domain:` under `config :lagrange_hosting, Lagrange.Hosting.Routing` comes from
  the deployment and has no default — see `base_domain/1`. Local dev uses
  `*.localhost`, which browsers resolve to loopback without DNS and for which
  no publicly trusted certificate can be issued.
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.Routing.Changes.NormalizeHostname

  @frame_label_prefix "frames-"

  @doc """
  The hostname a tenant's design frames are served from.

  `frames-<tenant id with its dashes removed>.<base domain>`. Deterministic in
  the tenant id alone, and answerable without a database.

  Requires `:base_domain` in `opts` or in `:lagrange_hosting, Lagrange.Hosting.Routing`
  configuration; there is no default, so deriving under an unconfigured
  domain surfaces as a certificate request for a domain the platform does not
  control.

  The hostname discloses nothing beyond the tenant id, so it's safe to hand a
  browser as an origin.
  """
  @spec frame_hostname(String.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def frame_hostname(tenant_id, opts \\ [])

  def frame_hostname(tenant_id, opts) when is_binary(tenant_id) do
    with {:ok, base} <- base_domain(opts),
         {:ok, hex} <- tenant_id_hex(tenant_id) do
      hostname = NormalizeHostname.normalize("#{@frame_label_prefix}#{hex}.#{base}")

      case NormalizeHostname.validate(hostname, :derived) do
        :ok -> {:ok, hostname}
        {:error, message} -> {:error, {:invalid_frame_hostname, hostname, message}}
      end
    end
  end

  def frame_hostname(other, _opts), do: {:error, {:not_a_tenant_id, other}}

  @doc """
  The tenant a frame hostname names, or `{:error, :not_a_frame_hostname}`.

  Parses rather than prefix-matches: a derived environment address is
  `<label>[-staging|-<hex>].<base>`, and a project named `frames` can allocate
  a label starting with `frames-` too. Only a hostname whose first label is
  exactly `frames-` followed by 32 hexadecimal characters, on the configured
  base domain, counts. Everything else is refused.
  """
  @spec tenant_id_from_frame_hostname(String.t(), keyword()) ::
          {:ok, String.t()} | {:error, term()}
  def tenant_id_from_frame_hostname(hostname, opts \\ [])

  def tenant_id_from_frame_hostname(hostname, opts) when is_binary(hostname) do
    with {:ok, base} <- base_domain(opts),
         {:ok, label} <- frame_label(NormalizeHostname.normalize(hostname), base),
         {:ok, hex} <- frame_label_hex(label) do
      uuid_from_hex(hex)
    end
  end

  def tenant_id_from_frame_hostname(_other, _opts), do: {:error, :not_a_frame_hostname}

  defp tenant_id_hex(tenant_id) do
    hex = tenant_id |> String.downcase() |> String.replace("-", "")

    if byte_size(hex) == 32 and hex?(hex),
      do: {:ok, hex},
      else: {:error, {:not_a_tenant_id, tenant_id}}
  end

  # Exact-suffix, so `frames-<hex>.other.example.com` is not read as a frame
  # hostname on `example.com`.
  defp frame_label(hostname, base) do
    suffix = "." <> base

    if String.ends_with?(hostname, suffix) do
      label = String.replace_suffix(hostname, suffix, "")

      if label == "" or String.contains?(label, "."),
        do: {:error, :not_a_frame_hostname},
        else: {:ok, label}
    else
      {:error, :not_a_frame_hostname}
    end
  end

  defp frame_label_hex(@frame_label_prefix <> hex), do: {:ok, hex}
  defp frame_label_hex(_label), do: {:error, :not_a_frame_hostname}

  defp uuid_from_hex(hex) when byte_size(hex) == 32 do
    if hex?(hex) do
      <<a::binary-8, b::binary-4, c::binary-4, d::binary-4, e::binary-12>> = hex
      {:ok, Enum.join([a, b, c, d, e], "-")}
    else
      {:error, :not_a_frame_hostname}
    end
  end

  defp uuid_from_hex(_hex), do: {:error, :not_a_frame_hostname}

  defp hex?(value), do: Regex.match?(~r/\A[0-9a-f]+\z/, value)

  @doc """
  The configured base domain, normalised, or `:base_domain_not_configured`.

  Public so other address-deriving code reads the same configuration under
  the same no-default rule, rather than spelling `Application.get_env/3`
  again. A fallback would derive addresses under a domain nobody configured,
  surfacing only as a certificate request for a domain the platform does not
  control.
  """
  @spec base_domain(keyword()) :: {:ok, String.t()} | {:error, :base_domain_not_configured}
  def base_domain(opts) do
    case Keyword.get(opts, :base_domain) ||
           Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing, [])[:base_domain] do
      nil -> {:error, :base_domain_not_configured}
      base when is_binary(base) -> {:ok, NormalizeHostname.normalize(base)}
    end
  end
end
