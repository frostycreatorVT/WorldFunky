# World Funky (ALPHA!)

Created solo by **Frosty** (`frostycreatorVT`).

> An experimental **Friday Night Funkin'** modding engine prototype built in HaxeFlixel.  
> Archived as open source so anyone can inspect it, fork it, fix bugs, or build their own version.

---

## Status: Archived (Fork Freely)

Development on **World Funky (ALPHA!)** has stopped.

- I do **not** monitor GitHub Issues, Discussions, or Pull Requests.
- I do **not** ship updates, hotfixes, or prebuilt `.exe` / `.apk` releases here.
- If you want to fix bugs, update dependencies, or take the engine in a new direction, make your own **Fork** and publish builds under your own account.
- Community forks live on their owners' profiles. Browse them at `https://github.com`.

---

## What This Prototype Explores

- **Cross-engine mod experiments:** loading and testing mod layouts inspired by multiple FNF ecosystems (V-Slice, P-Slice, Psych, Codename, Kade, and Legacy formats).
- **In-engine mod browsing:** early GameBanana browsing experiments directly inside the client.
- **Visual editing tools:** prototypes for camera keyframes, effects zones, and arrow motion / modchart tweaking without editing code by hand.
- **Extra chart difficulties:** support experiments for `Erect`, `Nightmare`, and `Eject` alongside standard difficulties.
- **Packaging & platform scripts:** helper scripts in the repository for Windows single-executable bundling and cross-platform builds.

Because this is an archived alpha, expect rough edges, incomplete features, and version-specific Haxelib quirks.

---

## Repository Layout

| Path | Purpose |
| :--- | :--- |
| `source/` | Core Haxe / HaxeFlixel game and editor source code |
| `assets/` | Prototype data, UI assets, and resources |
| `packaging/` | Packaging scripts (including Windows single-exe helpers) |
| `Project.xml` | Lime / OpenFL project configuration |
| `build_windows.bat` | Windows build helper |
| `build_crossplatform.sh` | Shell build helper for Unix-like environments |
| `build_android_apk.bat` | PC-side Android build helper |
| `LICENSE` | MIT License text and copyright notice |
| `SECURITY.md` | Support status and third-party build notice |

Build artifacts (`export/`) are intentionally excluded from source control.

---

## Building from Source

No prebuilt binary is included in the repository. You need:

1. **Haxe** and **Neko**
2. **Lime**, **OpenFL**, **HaxeFlixel**, and the libraries referenced in `Project.xml`
3. Your target platform's native toolchain (for example, Visual Studio C++ Build Tools on Windows)

Clone your fork (or this archive) and build from a terminal on PC:

```bash
git clone https://github.com
cd WorldFunky
haxelib run lime build windows
```

### Other Targets

- **macOS:** `haxelib run lime build mac`
- **Linux / SteamOS:** `haxelib run lime build linux`
- **Android:** `haxelib run lime build android`

Android builds still run on a **PC** (Windows, macOS, or Linux) after setting up the Android SDK and NDK with Lime — not on a phone. Copy the resulting `.apk` to your device afterward.

### Optional Windows Single-Exe Helper

After a Windows release build succeeds, inspect `packaging/windows_single/make_single_exe.ps1` if you want to bundle the output into a single executable. Check script paths before running it in a fork.

---

## Forks, Responsibility & Safety

- **Third-party forks are not mine.** Builds, installers, and patches published from forks are created and maintained by other people, not by **Frosty**.
- **Mods and scripts run code.** Only launch builds, mods, and scripts from sources you trust.
- **No warranty.** As stated in `LICENSE`, the code is provided *"as is"*, without warranty of any kind. Nothing in this repository guarantees compatibility with future OS updates, Haxelib releases, or third-party mods.
- **Third-party IP.** Friday Night Funkin' and any third-party mods or assets you load remain the property of their respective owners.

---

## Credits & License

Released under the **MIT License** — see [`LICENSE`](./LICENSE).

When you fork, modify, compile, or redistribute this codebase:

1. Keep the `LICENSE` file and copyright notice intact.
2. Credit **Frosty (`frostycreatorVT`)** as the original creator of **World Funky (ALPHA!)**.
3. Make it clear that your fork or build is an unofficial modification, not an official release from Frosty.

---

## Tips & Support (Sponsor)

Optional tips are available through the **Sponsor** button at the top of this GitHub repository (configured via `.github/FUNDING.yml`, pointing to Ko-fi `frostycreationvt`).

- Tips are strictly voluntary appreciation for the work already shared here.
- Tipping does **not** buy bug fixes, Pull Request reviews, custom features, or new releases for **World Funky (ALPHA!)**.
- If you prefer not to tip, fork freely anyway — that is what the MIT License is for.
