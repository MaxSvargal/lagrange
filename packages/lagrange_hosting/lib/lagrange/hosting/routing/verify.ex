defmodule Lagrange.Hosting.Routing.Verify do
  @moduledoc """
  Observes whether an attached hostname is directed at this registration's
  own environment.

  "Does it resolve to the platform?" is not a proof — it is the premise of
  the attack this module exists to defeat. A custom domain is released when
  its environment is destroyed and the row is deleted, while the customer's
  DNS goes on pointing here. A check for "resolves to the platform" would
  pass for whoever attaches that hostname next, which is the takeover. Every
  proof below is therefore per registration: an observation only somebody
  with control of the hostname's DNS could arrange for this particular
  registration.

  Two proofs, either sufficient:

    * CNAME. The chain terminates at the hostname recorded (never
      recomputed) for this registration's own environment, read through
      `Lagrange.Hosting.Routing.Address.for_environment/2`.
    * TXT. `_<slug>-challenge.<hostname>` carrying this registration's own
      token — the fallback for apex domains and anyone whose provider gives
      them an A record instead of a CNAME.

  CNAME is tried first, since it is the record the customer needed anyway.
  Neither succeeding leaves the registration `:pending` and returns the
  reasons, which the Studio page shows so the customer can fix their zone.
  Nothing here writes; promotion is `mark_verified`'s, keeping observation
  and write apart so a resolver can't authorize anything on its own.

  Not on the handshake path: this is called from a worker.
  `Authorize.decide/1` reads persisted state and performs no resolution.
  """
  @moduledoc tier: :public
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Verification.Resolver

  @default_verification_window_hours 72

  @old_challenge_label "_axonn-challenge"

  @type proof :: :cname | :txt
  @type refusal :: {:no_proof, [{proof(), term()}]} | :not_verifiable

  @doc """
  Attempts both proofs for `registration`.

  Returns `{:ok, proof}` when one succeeds, or `{:error, refusal}` carrying
  what each attempt observed.

  Only a `kind: :custom` registration that is still `:pending` is verifiable: a
  derived hostname has nothing to prove, and an already-active one has either
  proved it or predates this change, neither of which this re-decides.
  """
  @spec verify(DomainRegistration.t()) :: {:ok, proof()} | {:error, refusal()}
  def verify(%DomainRegistration{kind: :custom, status: :pending} = registration) do
    case cname_proof(registration) do
      :ok ->
        {:ok, :cname}

      {:error, cname_reason} ->
        case txt_proof(registration) do
          :ok -> {:ok, :txt}
          {:error, txt_reason} -> {:error, {:no_proof, [cname: cname_reason, txt: txt_reason]}}
        end
    end
  end

  def verify(%DomainRegistration{}), do: {:error, :not_verifiable}

  @doc """
  The name the customer publishes the TXT challenge at.

  Built on the stored hostname, which `NormalizeHostname` already lower-cased
  before the unique index saw it — so "Example.COM" and "example.com" do not
  need two different challenge names.
  """
  @spec challenge_name(DomainRegistration.t() | String.t()) :: String.t()
  def challenge_name(%DomainRegistration{hostname: hostname}), do: challenge_name(hostname)

  def challenge_name(hostname) when is_binary(hostname),
    do: "_#{Lagrange.Config.product_slug()}-challenge.#{hostname}"

  @doc """
  When `registration` is released for want of proof.

  Derived from `inserted_at` and the configured window rather than stored:
  one arithmetic for every row. the product's domain verification waits the same
  window from its admission, which is the row's creation.
  """
  @spec deadline(DomainRegistration.t()) :: DateTime.t()
  def deadline(%DomainRegistration{inserted_at: inserted_at}) do
    DateTime.add(inserted_at, verification_window_hours() * 60 * 60, :second)
  end

  @doc """
  The window a custom domain has to prove control, in hours.

  Defaulted, unlike `Derive`'s `:base_domain`: a missing base domain would
  derive addresses under a domain nobody controls, while a missing window
  here would only mean pending registrations are never swept. 72 hours is a
  judgment about how long a customer takes to reach whoever administers
  their DNS. Change it in configuration, not here.
  """
  @spec verification_window_hours() :: pos_integer()
  def verification_window_hours do
    Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing, [])[
      :verification_window_hours
    ] ||
      @default_verification_window_hours
  end

  @doc """
  The CNAME target the customer must point `registration`'s hostname at.

  Exposed so the Studio page shows the same value the proof below compares
  against, rather than a second construction of it that could drift.
  """
  @spec expected_target(DomainRegistration.t()) :: {:ok, String.t()} | {:error, term()}
  def expected_target(%DomainRegistration{environment_id: environment_id}) do
    Lagrange.Hosting.Routing.Address.for_environment(environment_id)
  end

  defp cname_proof(registration) do
    with {:ok, expected} <- expected_target(registration),
         {:ok, chain} <- Resolver.cname_chain(registration.hostname) do
      # ⚠️ Terminates at, not "appears anywhere in": a chain passing through the
      # derived name points elsewhere, at a host the platform does not serve.
      case List.last(chain) do
        ^expected -> :ok
        nil -> {:error, {:no_cname, expected}}
        other -> {:error, {:cname_points_elsewhere, expected: expected, found: other}}
      end
    end
  end

  defp txt_proof(%DomainRegistration{verification_token: nil}), do: {:error, :no_token}

  defp txt_proof(%DomainRegistration{verification_token: token} = registration) do
    [first | rest] =
      Enum.uniq([
        challenge_name(registration),
        "#{@old_challenge_label}.#{registration.hostname}"
      ])

    with {:error, _} = refused <- published(first, token) do
      if Enum.any?(rest, &(published(&1, token) == :ok)), do: :ok, else: refused
    end
  end

  defp published(name, token) do
    case Resolver.txt(name) do
      {:ok, values} ->
        if Enum.any?(values, &constant_time_equal?(&1, token)) do
          :ok
        else
          # The observed values are deliberately NOT returned. They are
          # attacker-influenced strings from a zone the platform does not
          # control, and the count is enough for a customer to tell "I published
          # nothing" from "I published the wrong thing".
          {:error, {:txt_mismatch, published: length(values)}}
        end

      {:error, reason} ->
        {:error, {:txt_lookup_failed, reason}}
    end
  end

  # The token is a 256-bit CSPRNG value compared against records the customer
  # publishes, so there is no realistic timing oracle here -- the comparison
  # happens in a background sweep whose duration nobody observes. Constant-time
  # anyway, because the cheap habit is the one that survives this function being
  # called from somewhere that IS observable.
  defp constant_time_equal?(left, right) when is_binary(left) and is_binary(right) do
    byte_size(left) == byte_size(right) and :crypto.hash_equals(left, right)
  end

  defp constant_time_equal?(_left, _right), do: false
end
