# Security Policy

## Support Status

**World Funky (ALPHA!)** (`frostycreatorVT/WorldFunky`) is an archived experimental prototype released under the **MIT License** (`LICENSE`).

| Version | Status | Security Fixes |
| :--- | :--- | :--- |
| `ALPHA` (`main`) | Archived | None (unmaintained) |

- I do **not** monitor Issues, Discussions, or Pull Requests.
- I do **not** ship security updates, dependency bumps, or prebuilt `.exe` / `.apk` files.
- If you need a fix, make your own **Fork**, patch it there, and ship builds under your own account.

---

## Original Owner Notice (No Oversight)

The original owner of this source (**Frosty**, `frostycreatorVT`) is **not** aware of—and does **not** track, review, approve, or supervise—what happens to this open-source codebase after archival.

- That includes forks, reuploads, modified builds, patches, bundled mods, scripts, mirrors, and claims made elsewhere.
- I will not know if someone introduces bugs, breaking changes, or malicious code in a copy.
- Keeping `LICENSE` or crediting **Frosty** means attribution only—not endorsement, review, or involvement.

---

## Reporting a Vulnerability

1. Do **not** post exploit code, payloads, or step-by-step abuse details in public Issues.
2. Open a private report under this repository's **Security** tab (**Report a vulnerability**) if Private Vulnerability Reporting is enabled.
3. Because this repository is archived, private reports are informational only and may go unanswered.
4. Fork maintainers are responsible for triaging and patching issues in their own forks.

---

## Scope & Common Risk Areas

If you audit or maintain a fork of this codebase, check these areas first:

- **Mods & scripts:** third-party mods, charts, and scripts can execute unintended logic or break runtime state.
- **Archive extraction:** validate paths when unpacking downloaded archives to prevent path traversal (writing outside the intended folder).
- **Network requests:** review URL handling, redirects, timeouts, and error paths in any mod-browsing or download code.
- **Packaging scripts:** inspect `packaging/` scripts and paths before running them in a fork.
- **Outdated libraries:** pinned Haxe, Lime, OpenFL, and HaxeFlixel versions may carry unpatched upstream bugs.

---

## Third-Party Forks & Builds

- Forks, installers, `.exe` files, and `.apk` files are built and distributed by other people, not by **Frosty** (`frostycreatorVT`).
- Only run builds and mods you trust, and check the source before compiling.

---

## No Warranty

As stated in [`LICENSE`](./LICENSE), this software is provided *"as is"*, without warranty of any kind. Nothing here guarantees safe execution on your machine or compatibility with third-party content.

---

## Tips (Sponsor)

Optional tips live under the **Sponsor** button at the top of this repository (`.github/FUNDING.yml`, Ko-fi `frostycreationvt`). Tipping does **not** buy security fixes, triage, or support for **World Funky (ALPHA!)**.

