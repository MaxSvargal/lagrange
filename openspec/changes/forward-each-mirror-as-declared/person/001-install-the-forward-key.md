Recommended: none
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Install the forward key of each mirror whose estate forward is `to:`

Task 5.1 of tasks.md. A loop host holds no credential the play installs
(`deployment/FR-303`), so a person makes and registers each key. For each
repository NAME whose estate forward is `[to: :public]` (today: Lagrange):

1. On the loop host, as the mirror owner, run
   `ssh-keygen -t ed25519 -N '' -C 'lagrange forward NAME' -f ~/.ssh/lagrange_forward-NAME`.
   The private key never leaves the host.
2. Add `~/.ssh/lagrange_forward-NAME.pub` to the public repository as a
   deploy key with write access, and nothing else. A deploy key opens one
   repository, so each repository gets its own key.
3. On the workstation, run `mix host.converge` in the host repository. Its
   output names the mirror with `forwards to` the URL (`deployment/FR-467`)
   and sets the key's owner and mode.
4. Wait for the next push to the mirror's `main` at `green`, or run
   `lagrange-green` as the mirror owner, then read the mirror's
   `forward.state`: its `refs/heads/main` line ends in `ok`, and the public
   repository's `main` names the same commit.
5. Run `mix lagrange.platform connect --repo NAME` on each workstation
   checkout. Its output names the push URL it removed (`deployment/FR-469`).

Verify `mix lagrange.platform check` prints `ok forward:NAME`.
