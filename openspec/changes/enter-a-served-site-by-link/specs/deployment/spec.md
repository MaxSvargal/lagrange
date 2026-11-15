## ADDED Requirements

### Requirement: `deployment/FR-404` - an entry link lets a browser into a served row without a basic-auth prompt

For each serving row the `loop_host` role SHALL derive an entry token and a
cookie value from the row's basic-auth password, write them once into files
only root reads, and write them again only when the password changes. The
row's Caddy site SHALL answer a request for `/_lagrange/enter/<entry token>`
with a redirect to `/` that sets the cookie `__Host-lagrange_enter=<cookie
value>` with `Path=/`, `Max-Age=2592000`, `Secure`, `HttpOnly` and
`SameSite=Lax`, SHALL proxy a request that carries that cookie to
`127.0.0.1:port` without asking for basic auth, and SHALL ask for basic auth on
every other request as `deployment/FR-345` does, an entry path with another
token or a cookie with another value included. `lagrange-serve --link ROW`,
run as root, SHALL print `https://<domain>/_lagrange/enter/<entry token>` and
nothing else; the loop owner's sudoers entry SHALL NOT allow it. `mix
host.serve_link ROW` SHALL run it on the loop host over ssh through `sudo -n`
and print its output. No other command, file in the repository, inventory value
or log SHALL hold the token or the cookie value.

#### Scenario: the entry link sets the cookie and goes home {#deployment/FR-404/S1}

- GIVEN a converged serving row `shop` on `shop.example.test` with entry token T and cookie value C
- WHEN a browser without credentials requests `/_lagrange/enter/T`
- THEN the site answers 302 to `/` with `Set-Cookie: __Host-lagrange_enter=C; Path=/; Max-Age=2592000; Secure; HttpOnly; SameSite=Lax` and asks for no credentials

#### Scenario: the cookie passes and nothing else does {#deployment/FR-404/S2}

- GIVEN the converged row of S1
- WHEN a request to `/` carries `Cookie: other=1; __Host-lagrange_enter=C`, and another carries `__Host-lagrange_enter` with any other value
- THEN the first is proxied to `127.0.0.1:4950` without credentials and the second gets 401 with the basic-auth challenge

#### Scenario: a wrong token gets basic auth and no hint {#deployment/FR-404/S3}

- GIVEN the converged row of S1
- WHEN a browser without credentials requests `/_lagrange/enter/` followed by any value other than T
- THEN the site answers 401 with the basic-auth challenge, as for any other path, and sets no cookie

#### Scenario: the token and cookie follow the password {#deployment/FR-404/S4}

- GIVEN a row whose secrets were made once
- WHEN the role makes them again with the password unchanged, and then after the password file was removed
- THEN the first run writes nothing and keeps T and C, and the second makes a new password, a new hash, a new T and a new C, each different from the other and 64 hexadecimal characters long

#### Scenario: the host prints the link and the loop owner cannot {#deployment/FR-404/S5}

- GIVEN the converged row of S1
- WHEN root runs `lagrange-serve --link shop`, and then `lagrange-serve --link nope` for a row that serves nothing
- THEN the first prints `https://shop.example.test/_lagrange/enter/T` and exits 0, the second exits 2 naming `nope`, and the rendered sudoers entry of the loop owner matches no `--link` invocation

#### Scenario: the owner's machine prints the link {#deployment/FR-404/S6}

- GIVEN a loop host inventory whose `loop` group holds one host reached as `admin@loop.example.test`
- WHEN the person runs `mix host.serve_link shop`
- THEN it runs `ssh admin@loop.example.test 'sudo -n /usr/local/sbin/lagrange-serve --link shop'` and prints that command's output, and a row name that is no account name or an unknown option is refused before any connection
