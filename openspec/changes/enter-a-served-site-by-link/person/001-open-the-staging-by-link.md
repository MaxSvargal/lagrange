Recommended: none
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# From `dev-server-host`, converge the loop host, print the RESHER staging link and open it in the Claude desktop browser pane. {no-behavior: a check on a real host}

1. `mix host.converge -- --tags loop_host` in `dev-server-host`. The run writes `enter_link`, `enter_cookie` and the new site for each serving row; the passwords do not change.
2. `mix host.serve_link resher` prints `https://resher.130-17-17-61.sslip.io/_lagrange/enter/<token>`.
3. Open that link in the browser pane: it lands on the staging's `/` with no prompt. Keep the link out of chats and notes; to rotate it, remove `/etc/lagrange/serve/resher/basic_auth` on the host and converge again.

Task 3.4 of tasks.md.
