defmodule Lagrange.Resource.Test.Fakes do
  @moduledoc "The ports the kernel suite binds: operator access, the outbox and the verification recorder."

  defmodule Operator do
    @moduledoc "An operator actor; `stepped_up?` stands for a recent second factor."
    defstruct id: nil, stepped_up?: false
  end

  defmodule OperatorCheck do
    @moduledoc false
    use Ash.Policy.SimpleCheck

    @impl true
    def describe(_opts), do: "actor is an operator"

    @impl true
    def match?(actor, _context, _opts), do: is_struct(actor, Operator)
  end

  defmodule StepUpCheck do
    @moduledoc false
    use Ash.Policy.SimpleCheck

    @impl true
    def describe(_opts), do: "operator confirmed a second factor recently"

    @impl true
    def match?(%Operator{stepped_up?: stepped_up?}, _context, _opts), do: stepped_up?
    def match?(_actor, _context, _opts), do: false
  end

  defmodule Audit do
    @moduledoc false
    use Ash.Resource.Change

    @impl true
    def change(changeset, _opts, _context), do: changeset

    @impl true
    def atomic(changeset, _opts, _context), do: {:ok, changeset}
  end

  defmodule HouseWork do
    @moduledoc false
    use Ash.Resource.Validation

    @impl true
    def validate(_changeset, _opts, _context), do: :ok

    @impl true
    def atomic(_changeset, _opts, _context), do: :ok
  end

  defmodule Outbox do
    @moduledoc false
    @behaviour Lagrange.Resource.Effects.Outbox

    @impl true
    def record(_entry), do: {:ok, :recorded}

    @impl true
    def recorded?(_effect, _key, _tenant_id), do: false

    @impl true
    def run_due, do: :ok
  end

  defmodule Recorder do
    @moduledoc "Writes each violation to `recorded_violations` in the test repo."
    @behaviour Lagrange.Verification.Recorder

    @impl true
    def record(violation) do
      Lagrange.Resource.TestRepo.insert_all("recorded_violations", [
        %{subject: violation.subject, check: to_string(violation.check)}
      ])
    end
  end
end
