#!/usr/bin/env bash
set -euo pipefail

: "${PACKAGE_JSON_BASE64:?}" "${NODE:?}" "${DEST:?}" "${INPUTS:?}"

smoke() {
	local dir="$1" node="$2" work root status verdict
	local binds=()

	work="$(mktemp -d)"
	install -d -m 0777 -- "$work/.tmp"
	ln -s -- "$dir/node_modules" "$work/node_modules"
	cat >"$work/smoke.mjs" <<-'SMOKE'
		import { chromium } from "playwright";
		const options = { args: ["--disable-gpu"] };
		const browser = await chromium
			.launch({ ...options, channel: "chromium" })
			.catch(() => chromium.launch(options));
		const page = await browser.newPage({ viewport: { width: 390, height: 300 } });
		await page.setContent("<h1 style='font:48px serif'>Lagrange</h1>");
		await page.screenshot({ path: "/workspace/smoke.png" });
		await browser.close();
	SMOKE

	for root in /usr /lib /lib64 /bin /sbin /etc/fonts; do
		[ -e "$root" ] && binds+=(--ro-bind "$root" "$root")
	done
	binds+=(--ro-bind "$node" "$node" --ro-bind "$dir" "$dir")

	status=0
	bwrap "${binds[@]}" \
		--bind "$work" /workspace --chdir /workspace \
		--proc /proc --dev /dev \
		--unshare-net --unshare-pid --unshare-ipc --unshare-uts \
		--die-with-parent \
		--clearenv \
		--setenv PATH "$node/bin:/usr/bin:/bin" \
		--setenv HOME /workspace \
		--setenv TMPDIR /workspace/.tmp \
		--setenv PLAYWRIGHT_BROWSERS_PATH "$dir/ms-playwright" \
		-- node smoke.mjs || status=$?

	if [ "$status" -eq 0 ] && [ -s "$work/smoke.png" ]; then
		verdict=0
	else
		verdict=1
	fi
	rm -rf -- "$work"
	return "$verdict"
}

stage="$DEST.new.$$"
old="$DEST.old.$$"
rm -rf -- "$stage"
install -d -m 0755 -- "$stage"
printf '%s' "$PACKAGE_JSON_BASE64" | base64 -d >"$stage/package.json"

if ! (cd -- "$stage" &&
	PATH="$NODE/bin:$PATH" npm install --omit=dev --no-audit --no-fund --no-save >/dev/null &&
	{
		PATH="$NODE/bin:$PATH" PLAYWRIGHT_BROWSERS_PATH="$stage/ms-playwright" \
			npx --no-install playwright install --with-deps chromium >/dev/null ||
			{
				printf 'full Chromium did not install; the headless shell alone\n' >&2
				PATH="$NODE/bin:$PATH" PLAYWRIGHT_BROWSERS_PATH="$stage/ms-playwright" \
					npx --no-install playwright install --with-deps --only-shell chromium >/dev/null
			}
	}); then
	rm -rf -- "$stage"
	printf 'the browser did not install; %s is unchanged\n' "$DEST" >&2
	exit 1
fi

printf '%s\n' "$INPUTS" >"$stage/.inputs"
chown -R root:root -- "$stage"
chmod -R u=rwX,go=rX -- "$stage"

if ! smoke "$stage" "$NODE"; then
	rm -rf -- "$stage"
	printf 'Chromium does not start under a Beam confinement; %s is unchanged\n' "$DEST" >&2
	exit 1
fi

[ -e "$DEST" ] && mv -- "$DEST" "$old"
mv -- "$stage" "$DEST"
rm -rf -- "$old"
