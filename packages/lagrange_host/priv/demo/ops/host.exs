# The demo product root `mix host.rehearse` uses for a package's Molecule scenario when
# the working directory has no `ops/host.exs`, as in the Lagrange checkout (`deployment/FR-226`).
# Its `ops/ansible` links the package's own pin and collection requirements.
%{release: "demo"}
