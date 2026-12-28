# HL4W NixOS Configuration Changelog

All significant project changes will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

> Convention: the version number follows the pinned NixOS release generation (`v0.1.NN` ⇔ NixOS `26.NN`, see the [glossary](glossary.md)) and only changes when the generation changes. **Within a generation the number is frozen**; each commit opens a new section with the current date, and all changes made on the same day are grouped under that section.

## [v0.1.5] - 2026-12-24
> Version node pinned to `nixos-26.05`: `v0.1.5` ⇔ NixOS 26.05 (scheme in the [glossary](glossary.md)). The number stays frozen within the 26.05 generation; the date sections below record every change made in that generation, by commit date.

### 2026-12-28

#### Changed
- **Cache list consolidated into `lib/cache.nix`, mirrors cut to three, `connect-timeout` added** (new `lib/cache.nix`, new `scripts/lib/nix-cache.sh`; changed `flake.nix`, `modules/system/default.nix`, `scripts/setup-disk{,_en}.sh`): (1) the list used to exist in four places — `nixConfig.extra-substituters` in `flake.nix`, the outputs let-block in `flake.nix`, the fallback in `modules/system/default.nix`, and the inline heredoc in `setup-disk{,_en}.sh` — so every edit touched four files. The Nix side now keeps only `lib/cache.nix` (both `nixConfig` and the outputs `import` it, and the module fallback references it); on the shell side `scripts/lib/nix-cache.sh` is restored and sourced by both setup-disk scripts **after** cloning, which then call `nix_cache_write_live_conf`, and the inline heredocs are gone. That logic previously had to run before cloning and therefore could not be sourced; moving it after cloning costs nothing except the `nix-env -iA nixos.git` safety net (used only when the Live ISO ships no git), which now pulls one package from the ISO's default cache. (2) BFSU (`mirrors.bfsu.edu.cn`) is dropped: every substituter needs its own narinfo lookup per missing path (a 404 is still an HTTP round trip), and USTC + Tsinghua + official already cover "domestic acceleration, official fallback"; Nix picks by the narinfo `Priority` field and does no latency probing, so extra mirrors never speed things up — they only add lookups. (3) `nix.settings.connect-timeout = 10`: Lix defaults to `0` (no limit), so a blocked or blackholed mirror makes every missing path hang until the kernel TCP timeout — nix looks frozen instead of skipping ahead. The `--option connect-timeout 60` in `install.sh` is a client-side flag for flake inputs (GitHub tarballs) and unrelated to mirror lookups
- **Desktop Action expansion turned off in anyrun, removing the "one app, several similar rows" effect** (`home/common/anyrun/applications.ron`): searching `firefox` showed `Firefox` alongside a `New Profile` row (actually `Profile Manager`). The cause is not the same `.desktop` file being scanned from several `XDG_DATA_DIRS` directories — in v25.12.0 `plugins/applications/src/scrubber.rs` keys its `HashMap` on `format!("{}{}", name, icon)` (neither the desktop ID nor the file path), so copies sharing a name and icon collapse and the `$XDG_DATA_HOME` pass runs last and overwrites the earlier ones. The real cause is `desktop_actions: true`: every `[Desktop Action …]` section becomes its own entry (`name` from the action, `icon` and `desc` borrowed from the parent entry, `is_action = true`), and `get_matches` in `lib.rs` applies `score *= 2` to actions, so those rows crowd into `max_entries: 6` and sit next to the main entry when the app name is typed (`desc`, i.e. the parent name, is scored too). Set to `desktop_actions: false`; the cost is losing Firefox's New Window / New Private Window / Profile Manager shortcuts (nixpkgs 26.05 generates those three sections via `makeDesktopItem` in `wrapper.nix`). The "shadow it with a same-name `.desktop`" route was not taken: the plugin never reads `Hidden`, and `NoDisplay=true` merely keeps that file from being loaded instead of overriding an already-collected system entry — anything finer needs a source patch or a different launcher
- **Fixed the duplicated `cache.nixos.org` in `/etc/nix/nix.conf`** (`modules/system/default.nix`): the cause is not in this repo. In the locked nixpkgs `9aa1957a`, `nixos/modules/config/nix.nix` merges `substituters = mkAfter [ "https://cache.nixos.org/" ];` in its config section — `mkAfter` is `mkOrder 1500`, so **the priority stays 100; it is not `mkDefault`** — and `types.listOf types.str` merges by concatenation, so our three entries plus nixpkgs' one become four, with the official cache appearing twice (one variant has a trailing slash, so the two strings are not equal, which is also why a file-level comparison like `lib/checks/cache-sync.sh` cannot catch it). `trusted-public-keys = [ "cache.nixos.org-1:…" ]` in the same block is a plain definition and likewise pads our two keys into three, duplicating `cache.nixos.org-1` (harmless, just untidy). Fix: wrap both in `lib.mkForce (...)` (priority 50 overrides nixpkgs' priority-100 definitions); the `nixSubstituters` / `nixTrustedPublicKeys` non-null branches and the `lib/cache.nix` fallback are unchanged, and since our list already contains the official cache nothing is lost. Verify with `nix eval .#nixosConfigurations.demo.config.nix.settings.substituters --apply 'l: builtins.length l'` going from 4 to 3
- **Install-time probing no longer pins the official cache last; it now competes under a 2× threshold** (`scripts/lib/nix-cache.sh`): the old rule was "reachable first → ascending `time_total` → `cache.nixos.org` always appended last", which is a pure loss abroad or behind a corporate egress — if both Chinese mirrors are unreachable, every missing path pays a full `connect-timeout` (10s) each before the official cache is asked, and Nix has no "this substituter is down" circuit breaker (network errors are not negative-cached), so that wait repeats per path. The official cache now takes part in the same grouped sort, but is only hoisted when it is **at least twice as fast as the fastest reachable mirror** (`official*2 <= fastest_mirror`); otherwise it stays after the reachable mirrors. Explicit branches cover the official cache being unreachable (last) and there being no reachable mirror at all (official hoisted, as the only usable source). Why 2×: `/nix-cache-info` is a few hundred bytes, so `time_total` mostly reflects DNS + handshake + RTT and **cannot measure NAR throughput**; treating "slightly lower RTT for the official cache" as "faster" would push domestic users onto a cross-border link (low RTT, low bandwidth), while an official cache that is clearly slower already belongs at the back and needs no special rule. Fallbacks are unchanged (no curl / all probes failed / count mismatch → static order) and so is the `NIX_CACHE_PROBE=off` switch. **Scope**: this only affects the Live ISO's `/etc/nix/nix.conf`; after installation the order still comes from the static list in `lib/cache.nix` (documented in the code comment). Verified with 23 assertions: official 0.05 vs mirrors 0.30/0.50 → hoisted; 0.40 → last; boundary 0.15 (exactly half) → hoisted, 0.16 → last; 0.90 → last; official unreachable → last; both mirrors unreachable → official hoisted; domestic 0.03/0.05 vs official 0.25 → order unchanged; all 11 original regressions pass
- **Binary cache tiers per host (cn / global)** (`lib/cache.nix`, `modules/system/default.nix`, `scripts/lib/host-config.sh`, `scripts/install{,_en}.sh`): `lib/cache.nix` gains `substitutersGlobal = [ "https://cache.nixos.org" ]` (official cache only), and `trusted-public-keys` is shared between tiers (the domestic mirrors re-serve the official signatures, so the global tier needs no extra key; a second tier would create a third copy of the keys). The module gains `nixfiles.cache.region = "cn" | "global"` (default `cn`), and `substituters` now has three branches: `global` → `substitutersGlobal`; otherwise a non-null `nixSubstituters` → that; otherwise the `substituters` from `lib/cache.nix`. **Key trade-off: an option rather than letting hosts override `nix.settings.substituters` directly** — that option already has a single `mkForce` definition, and a second `mkForce` in a host config **concatenates at the same priority** for `listOf` (`concatLists`, no error) and duplicates sources, while a plain definition is silently dropped by the `mkForce`. The option route keeps one definition and avoids introducing a second magic number such as `mkOverride 60`. `install.sh` / `install_en.sh` gain `-R/--cache-region=cn|global` (default `cn`); only when it is `global` **and** the host config is being generated/rewritten does the shared `host-config.sh` inject a commented `nixfiles.cache.region = "global";` line. `cn` writes nothing (it is the default, so domestic hosts see no pointless diff); with an existing config and no `-f` the files are untouched and only a `warn` prints the exact line to add. Verified by simulation: the line lands before the closing `}`, as a two-space-indented top-level attribute, with braces/parens/quotes balanced. The judgement call on whether to use the domestic mirrors at all is documented with a self-check in `docs/getting-started{,_en}.md`
- **Default tier field renamed `substituters` → `substitutersCN`** (`lib/cache.nix`, `flake.nix`, `modules/system/default.nix`, `lib/checks/cache-sync.nix`, four doc pairs): symmetric with `substitutersGlobal`, so the tier names carry an explicit region suffix and a future third tier can simply be added flat without renaming the default. **No behaviour change** — values, order, merge semantics and the three branches of `nixfiles.cache.region` are identical; only the field name moved. Every reference was updated: the definition and header in `lib/cache.nix`, `inherit (import ./lib/cache.nix) substitutersCN` and `specialArgs.nixSubstituters` in `flake.nix`, `(import ../../lib/cache.nix).substitutersCN` in the module, the one spot in `cache-sync.nix` that forwards expected values, and the samples/notes in `architecture{,_en}.md`, `faq{,_en}.md`, `getting-started{,_en}.md`. **Deliberately untouched**: `nix.settings.substituters`, the `substituters = …` key inside `/etc/nix/nix.conf`, the same key in both setup-disk fallback heredocs, and `NIX_CACHE_SUBSTITUTERS` in `scripts/lib/nix-cache.sh` — those are Nix setting names and repo-local variables, not this field. Backward compatibility: an external host or script referencing `(import ./lib/cache.nix).substituters` directly would now fail with attribute missing (`lib/cache.nix` is not a public API and nothing in the repo still does; historical CHANGELOG entries are left as-is by convention). Verified by re-extracting the expected values from the renamed field and running `cache-sync.sh` forward (all three copies match) plus two negative cases (swapped order reports per-item diff, a removed entry reports it missing); `bash -n` is 0 on every touched script
- **`substituters` restored as a compatibility alias in `lib/cache.nix`; `setup-disk{,_en}.sh` now forward `-R/--cache-region`** (`lib/cache.nix`, both `setup-disk` scripts, `getting-started{,_en}.md`): (1) the alias uses `let cnSubstituters = [ … ]; in { substitutersCN = cnSubstituters; substituters = cnSubstituters; … }`, so both fields point at the **same list value** rather than a copy; the comment states it is only the old name's entry point, always equals the domestic tier, and must not receive content when a new tier is added. External references such as `(import ./lib/cache.nix).substituters` therefore no longer break with attribute missing. (2) The installer flow could not pick a tier before: `INSTALL_ARGS` in `setup-disk{,_en}.sh` is a whitelist, so `-R` was dropped. Both scripts now parse `-R/--cache-region`, validate the value with `validate_choice` (`cn`/`global`), and only append `INSTALL_ARGS+=(-R "$CACHE_REGION")` when explicitly given (empty lets `install.sh` default to `cn`); each `--help` gained two explanatory lines. The command-line options table in the docs gained a matching `-R, --cache-region` row
- **README names swapped so English takes the bare name** (`README.md` ↔ `README_cn.md`; `docs/architecture{,_en}.md` and `docs/glossary{,_en}.md` synced): `git mv README.md README_cn.md` followed by `git mv README_en.md README.md` (freeing the target name first), so the forge renders English as the landing page and the Chinese file moves to the `_cn` suffix. That makes the root README a **reverse exception** to the `docs/` rule (bare name = Chinese, `_en` = English) - the exception is now stated in the architecture tree and in both glossaries so nobody infers the naming scheme from the README. Neither README body changed: relative links and in-page anchors travelled with the content and only one badge row was appended; `README_en.md` is not kept as a stub, so old raw URLs 404 by design. A repo-wide md link audit (24 files, relative paths, in-page anchors and raw forms) found no dangling targets, and each move is recorded as a 100% rename in its own commit
- **README language entry is now a badge** (`README.md` / `README_cn.md`): two shapes were tried first - (1) a centred line of its own at the top of each README, and (2) the same link inside the h1 as a `<sub>` note - and both were reverted (`3cbde8d`, `dc46fe0`). The entry is now a badge: a shields.io two-tone static badge built like the existing five (`style=flat-square&labelColor=1e1e1e`, message colour `3d3d3d`) appended to the end of the badge row - the English page reads `简体中文` and links to `./README_cn.md` (UTF-8 percent-encoded as `%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87`), the Chinese page reads `English` and links to `./README.md`, with byte-identical HTML on both sides
- **All nine doc pairs swapped so the bare names are English** (all nine pairs under `docs/`, the live references in `docs/architecture{,_cn}.md`, `docs/glossary{,_cn}.md` and `docs/CHANGELOG{,_EN}.md`, both READMEs, `lib/cache.nix`, `templates/host-template/configuration.nix`): renamed in two batches - first `git mv X.md X_cn.md` (nine files), then `git mv X_en.md X.md` (nine files); each batch is a 100% rename with zero line changes in its own commit (a path swap inside one commit is always recorded as modify + add + delete, hence the split). `docs/` now follows the same rule as the root README: bare name = English, `_cn` = Chinese. The change log was not part of this batch and was swapped separately right after (see the next entry). References were handled per language rather than by blind substitution: `X_en.md` → `X.md` (the English target is the bare name now); bare names inside Chinese docs → `X_cn.md`; the architecture tree and document table were swapped item by item and re-padded; the glossary cross-reference became `glossary_cn.md`; the two READMEs had their docs links updated separately (English side `docs/*_en.md` → `docs/*`, Chinese side `docs/*` → `docs/*_cn`); the Chinese comments in `lib/cache.nix` and the host template now point at the `*_cn.md` pages. Historical CHANGELOG entries keep their old file names by convention, so the English change log intentionally keeps one dead link to an old name. Repo-wide re-audit of all 24 md files: no broken anchors and exactly that one historical dead link
- **The change log joins the swap: `CHANGELOG.md` is English, `CHANGELOG_cn.md` is Chinese** (both change logs, `docs/architecture{,_cn}.md`, `docs/glossary{,_cn}.md`, `docs/getting-started{,_cn}.md`, both READMEs, the `flake.nix` header comment): `git mv CHANGELOG.md CHANGELOG_cn.md` followed by `git mv CHANGELOG_EN.md CHANGELOG.md`, each recorded as a 100% rename with zero line changes. One naming rule now covers the whole repository - bare name = English, `_cn` = Chinese - for the README, the nine doc pairs and the change log alike, so the earlier "the change log is the only exception" and "the README is named the other way round" notes in architecture and in both glossaries collapse into that single rule. References follow the target language: the Chinese README's change-log entry points at `CHANGELOG_cn.md` (its English entry at `CHANGELOG.md`), the English getting-started points at `CHANGELOG.md`, the Chinese one at `CHANGELOG_cn.md`, and the Chinese comment in the `flake.nix` header now names `docs/CHANGELOG_cn.md`. Historical entries keep their old file names by convention, so this file still carries one dead link to `getting-started_en.md`
- **Seven script pairs swapped under `scripts/`, bare names are English now** (14 files; comments in `home/common/shell.nix`, `home/common/wallpaper-watcher.nix`, `flake.nix`, `lib/cache.nix`, `lib/checks/cache-sync.nix`, `scripts/lib/nix-cache.sh`, `home/**`, `modules/**`, `hosts/**`, `templates/**`, plus 40 Chinese doc references): install / setup-disk / update / clean / wallpaper-color / wallpaper-watcher / lib/host-config follow `X.sh` -> `X_cn.sh` and `X_en.sh` -> `X.sh`; the three single-language scripts (`scripts/lib/nix-cache.sh`, `scripts/check-combos.sh`, `lib/checks/cache-sync.sh`) keep their names - the first is sourced by both setup-disk scripts, so a suffix there would break both install paths at once. Cross-script calls follow each file's own language: `setup-disk_cn.sh` chmods and runs `install_cn.sh`, `setup-disk.sh` runs `install.sh`, and the two installers point `HOST_CONFIG_LIB` at `host-config_cn.sh` / `host-config.sh`; the closing hint in `install_cn.sh` now names `./scripts/update_cn.sh`. **Runtime behaviour is unchanged**: the `readFile` in `home/common/shell.nix` and the `source` in `home/common/wallpaper-watcher.nix` explicitly target `*_cn.sh`, so the installed `wp-color` and wallpaper watcher stay Chinese, and the watcher is still deployed as `~/.config/wallpaper-watcher/wallpaper-watcher.sh` so upgrades leave no orphan file. Docs were handled per language - 40 bare Chinese references gained `_cn`, and the 5 `_en` references in English docs lost the suffix (the rest of the English docs' bare names now finally point at the English scripts). Historical entries keep their old file names. Verified: `bash -n` passes on all 17 scripts; the three greps (scripts, nix, md) show no `_en.sh` left; existence of both Nix-referenced paths checked. **Follow-up**: those two Nix references now use the bare (English) names, so after deployment `wp-color` output and the wallpaper-change notification switch to **English** - the only user-visible runtime change of this swap; the file still deployed under `~/.config` is `wallpaper-watcher.sh`, the same English script `source` points at, so no duplicate and no orphan is left, and the `_cn.sh` mentions in Nix comments reverted to the bare names too
- **`scripts/lib/nix-cache.sh` split into an English and a Chinese copy** (new English `scripts/lib/nix-cache.sh`, the original Chinese file renamed to `nix-cache_cn.sh`; changes in `scripts/setup-disk{,_cn}.sh` source lines and guards, `lib/checks/cache-sync{,.sh,.nix}`, `lib/cache.nix`, `flake.nix`, `modules/system/default.nix`, `docs/{architecture,faq,getting-started}{,_cn}.md`): `git mv` keeps history (100% rename), and the English file is a line-aligned rewrite - function names (`nix_cache_probe_substituters` / `nix_cache_write_live_conf`), variable names, probe ordering, the 2x threshold, every fallback branch and the `NIX_CACHE_PROBE` switch are identical; only comments, `info`/`warn`/`error` messages and the comment header written into `nix.conf` are translated. Structure check: two functions each, 125 code lines after stripping comments, 20 `if` statements each, and the comment-stripped line diff contains nothing but message strings. `setup-disk_cn.sh` now sources and guards `nix-cache_cn.sh`, while `setup-disk.sh` keeps `nix-cache.sh` (the English one). **A silently broken check was fixed on the way**: the `FILES` array in `lib/checks/cache-sync.sh` had been mangled into `scripts/setup-disk.sh scripts/setup-disk.sh` by the previous script rename (it used to be `setup-disk.sh` + `setup-disk_en.sh`), so `nix flake check` compared the same file twice and never looked at the Chinese heredoc; it is back to `setup-disk.sh` + `setup-disk_cn.sh`. The matching logic needs no Chinese substring (it only keys on `<< 'NIXEOF'` through a line starting with `NIXEOF`, stripping `#` comments before comparing), so an English heredoc works unchanged; 4 regression cases pass (positive on both files, wrong order, missing key, extra mirror). Side effect: the shell side now holds two copies of the list while `cache-sync` only covers the two setup-disk heredocs, so the two libs still need manual syncing (docs wording moved from "the only shell-side copy" to "one of two")
- **Fixed a path bug in checks, first exposed by a real-machine evaluation** (`lib/checks/cache-sync.nix:18`): `cache ? import ../../cache.nix` resolved from `lib/checks/` to `cache.nix` in the repository root, which does not exist (the real file is `lib/cache.nix`), so `nix flake check` failed with `Path 'cache.nix' does not exist in Git repository`. The checks had never actually been evaluated: `nix build .#nixosConfigurations.<host>` only reads `nixosConfigurations` and never forces the `checks` attribute, which is why the toplevel eval stayed green while checks failed. It now reads `../cache.nix`, matching `flake.nix` (`./lib/cache.nix`) and `modules/system/default.nix` (`../../lib/cache.nix`). The rest of `lib/checks/` was audited for the same class of mistake: `root ? ../..` points at the repo root (correct), `bash ${./cache-sync.sh}` exists next to the file, `niri.nix` / `hyprland.nix` contain no repo path references, and `pkgsFor` is passed in from `flake.nix` as `nixpkgs.legacyPackages.${system}`; also confirmed no shadow file such as `lib/checks/cache.nix` was ever created
- **cache-sync now covers both shell libs, so the list copies no longer rely on manual syncing** (`lib/checks/cache-sync.sh`, `lib/checks/cache-sync.nix`): the check used to compare only the two setup-disk fallback heredocs, while splitting `nix-cache*.sh` into English and Chinese had left two unverified copies on the shell side. Added shell-variable extraction: reads `NIX_CACHE_SUBSTITUTORS` / `NIX_CACHE_TRUSTED_PUBLIC_KEYS`, accepts `"..."`, `'...'` and bare values, supports trailing-backslash continuation and strips comments that sit outside the quotes; extraction (`lib_tokens`) and comparison (`compare_tokens`) are separate functions, so heredocs and libs share one item-by-item comparison and error format. **Anything that cannot be read is an error, never a silent pass**: a missing/renamed variable, a duplicate definition, an unterminated quote and an empty value each have their own message, while legitimate formatting changes (single quotes, continuation, trailing comment) still pass. Comparison semantics are unchanged: all four sources are compared item by item against the CN tier in `lib/cache.nix` (order counts), the two libs are transitively guaranteed to match each other through the shared expectation, and the global tier is not involved so it cannot cause false positives. **Two real problems surfaced on the way**: (1) the Chinese lib had always spelled the variable `NIX_CACHE_SUBSTITUTERS` (should be `SUBSTITUTORS`), diverging from the new English lib - harmless at runtime because it was self-consistent, but exactly the drift this check exists to kill; it is now `NIX_CACHE_SUBSTITUTORS` everywhere. (2) While rewriting, `... | compare_tokens` put the comparison in a subshell, losing the `FAILED` flag and printing FAIL yet exiting 0 - silent-pass in another form; replaced with process substitution / here-strings. 14 regression cases pass (positive with 8 ok fields; 3 heredoc and 7 lib negative classes; 2 legitimate formatting cases; 1 missing-file case)

#### Docs
- **`docs/{architecture,faq}{,_en}.md` aligned with the new mirror layout**: the list drops from four entries to three (BFSU removed), samples now show `lib/cache.nix` itself instead of `nixConfig`, and both pages state that `nixConfig`, the outputs and the module fallback all import it, so adding a mirror is a one-file edit; added the `connect-timeout = 10` note and the "why no more mirrors" rationale (one narinfo lookup per substituter per missing path, and Nix does no latency probing); the `scripts/lib/nix-cache.sh` description is now "sourced after cloning, writes the Live environment's config", matching the code
- **New "Abroad or on a corporate network: check the mirrors first" section in `docs/getting-started{,_en}.md`**: a `curl` loop that probes `/nix-cache-info` on all three sources (`-m 5`, printing `remote_ip` / `time_connect` / `time_starttransfer`, plus a header grab for `server` / `via` / `cf-ray`), how to read it (a cross-border `connect`, a `remote_ip` inside China, and no CDN traces in the headers all mean that mirror is a detour), and the caveat that `nix-cache-info` is a few hundred bytes and **cannot measure bandwidth**; the conclusion lands on `substituters` in `lib/cache.nix` (keep only the official cache when definitely abroad, or put it first when mixing locations), noting that the install-time probe only reorders the Live ISO's `nix.conf` and that `lib/cache.nix` is what takes effect long-term
- **Region tier documented in `docs/getting-started{,_en}.md` and `docs/architecture{,_en}.md`**: the `install.sh` options table gains `-R/--cache-region`, and the abroad section now splits "which line to change" into two cases (this host only: `--cache-region=global` or a hand-written `nixfiles.cache.region`; all hosts: edit `substituters` in `lib/cache.nix`), noting that `cn` is the default so domestic hosts need nothing; the architecture mirror section documents the two tiers, why the keys are shared, and why an option is mandatory instead of overriding `nix.settings.substituters` in a host (equal-priority `mkForce` concatenates)

### 2026-12-27

#### Changed
- **fastfetch logo is back to sixel, shrunk, with a terminal-only transparent variant** (`home/common/fastfetch.nix`, `.gite/assets/logo-term.svg`): `logo.type` is `sixel` and `source` points at the PNG rendered from `.gite/assets/logo-term.svg` (that SVG holds only the nine star `path`s — no gradient fill circle and no outline circle, fully transparent background); `width` / `height` drop from 26 × 13 character cells to 18 × 8 (about 158 × 155 pixels, roughly −57% in area; 18:8 is the square ratio for JetBrains Mono at 11pt, whose real cell is 0.6em : 1.32em ≈ 1 : 2.2), and the build-time `rsvg-convert -w 768` follows down to `-w 512`. Transparency holds because of what nixpkgs 26.05 pins: ImageMagick 7.1.2-35 ships its own encoder in `coders/sixel.c` (libsixel is no longer required), always writes `P2=1` in the DCS header (undrawn pixels keep whatever is underneath, i.e. transparent), and maps pixels with alpha < 50% onto a keycolor index that it then skips (`sixel_encode_impl` only sets a bit when `pix != keycolor`). The 2023 statement that "IM's sixel paints transparent pixels black" (fastfetch #656) came from the libsixel-era encoder and no longer applies to this version; foot 1.7+ honours `P2=1` as well. An intermediate revision used `logo.type = "chafa"` character art (transparent too, and it scales with the font), but it loses true colour and resolution, so sixel is the final choice. The mark is therefore split: `logo.svg` stays untouched (its `#2C2A3A → #22202F` radial-gradient fill circle) and remains the README logo — the dark disc is what keeps the light `#A5C9DA` / `#7FB7DF` strokes legible on a light page; `logo-term.svg` keeps only the stars for the terminal. Side effect: the info column now starts at column 18 instead of 26 (`width` decides), so raise `padding.right` if it feels cramped; sixel size is derived from character-cell pixels, so it follows the font size and `niri.outputScale`, and the 512px source still has headroom

### 2026-12-25

#### Changed
- **Lock-screen shortcut and power-menu entry added** (`modules/desktops/desktop.nix`, `home/common/niri.nix`, `home/common/niri-config.nix`, `home/common/hyprland.nix`, `home/common/rofi.nix`): the repo previously had no lock-screen entry at all (the `rofi.nix` comment even said "no lock program configured"), while noctalia-shell 4.7.6 and dms-shell 1.4.6 both ship a built-in lock screen (`WlSessionLock` + PAM). New system option `desktop.lockCommand` (`types.str`, **attrset lookup** keyed on `desktop.shell`: noctalia → `noctalia-shell ipc call lockScreen lock`, dms → `dms ipc call lock lock`; a missing key `throw`s instead of silently falling through, so a future shell tier is caught at eval time); `niri.apps.lock` / `hyprland.apps.lock` (`nullOr str`, defaulting to that option, `null` drops the whole bind) emit `Mod+Escape` / `SUPER + ESCAPE`; the rofi power menu grows from Logout / Reboot / Shutdown to Lock screen / Logout / Reboot / Shutdown, with Lock calling the same `desktop.lockCommand`, so shortcut and menu have a single source of truth and no hyprlock / swaylock is needed. IPC target/function names were verified against package sources (noctalia `Services/Control/IPCService.qml`: `target: "lockScreen"` / `function lock()`; DMS `quickshell/Modules/Lock/Lock.qml`: `target: "lock"` / `function lock()`)
- **Rofi launcher legibility and layout pass** (`home/common/rofi/config.rasi`, `home/common/niri.nix`, `home/common/hyprland.nix`): (1) overlay opacity `0.72 → 0.88` and `0.85 → 0.92` — at the old value the main box composited to `#5d5d69` over a bright wallpaper, leaving body text `#cdd6f4` at 4.49:1, just under the WCAG AA 4.5:1 threshold; (2) the placeholder and the `-mesg` hint line now use a new `@subtext` (`#a6adc8`) — the old `@muted` (`#6c7086`) scored 3.59:1 on `#181825` and as low as 2.26:1 over the overlay; (3) added `element-text selected.normal/active { text-color: @background }` as a fallback so a non-matching selected state cannot drop back to the built-in default theme's white-on-accent (2.11:1); (4) the font moves from `JetBrainsMono Nerd Font 12` to `Noto Sans Mono CJK SC 12` (falling back to `Noto Sans CJK SC`; both ship in `noto-fonts-cjk-sans`), so CJK and Latin share one family and the per-row line box stops jittering; (5) `listview` enables `scrollbar` with a 6px handle, `lines 8 → 6`, `window.width 900px → 720px`, and both visual gutters are normalised to 18px (left `13 + 5`, right `7 + 6 + 5`; with the 2px border that matches the left `imagebox` padding of 18); (6) `mode-switcher` becomes `enabled: false` — the prompt already shows the mode display name, so hiding the tab strip removes the duplicated APPS label; (7) the launcher command gains `-p '搜索'` and `-mesg 'Enter 启动 · Esc 取消'` (the `niri.apps.launcher` default and the `SUPER + SPACE` bind), so title and footer hint come from the CLI while the power menu's `-dmenu` is untouched
- **Launcher switched to anyrun, rofi becomes the fallback backend** (`home/common/anyrun.nix`, `home/common/anyrun/{config.ron,style.css,applications.ron}`, `home/common/{niri,hyprland,niri-config,lite,theme-gtk}.nix`, `home/hosts/demo.nix`): added the Wayland-native anyrun launcher (25.12.0 in nixpkgs 26.05; RON config + GTK4 CSS). The decisive reason is "one description line under each app name" — rofi 1.7's listview has a single global row height and single-line ellipsized text, so a second line is impossible; anyrun's match is already a vertical `[title, description]` box, and setting `hide_description: false` in `applications.ron` turns the second line on. `style.css` mirrors the existing rofi theme (Catppuccin Mocha, 720px, 10px rounding, 2px accent border, solid `#89b4fa` selected row with dark text, description inheriting the state color), and `config.ron` places the popup at 30% of the screen height (`y: Fraction(0.3)`, higher than centered). The `libapplications.so` plugin is symlinked from `${pkgs.anyrun}/lib` into `~/.config/anyrun/plugins/` by `anyrun.nix` (path derived from pkgs, not hardcoded). New options `niri.apps.launcherBackend` / `hyprland.apps.launcherBackend` (enum `rofi` / `anyrun`, default `anyrun`; an explicit `apps.launcher` still wins), and `lite.nix` now imports `anyrun.nix` too so slim hosts cannot end up with "backend is anyrun but anyrun is not on PATH". Also fixed `gtk4.theme` in `theme-gtk.nix` pointing at `gnome-themes-extra` — that package only ships gtk-3.0, so every GTK4 app logged `Failed to import …/gtk-4.0/gtk.css` and fell back to the built-in Adwaita; dropping the dead import removes the warning and leaves GTK3 untouched. `anyrun daemon` is started by niri's `spawn-at-startup` / Hyprland's `exec_cmd` when the anyrun backend is active, otherwise anyrun degrades to standalone mode (no clipboard, slower startup, plus a warning)
- **fastfetch logo swapped to the hl4w mark (sixel, true colour)** (`home/common/fastfetch.nix`): `logo.type` moves from `builtin` (the NixOS snowflake) to `sixel`, with `source` pointing at a PNG rendered from the repo mark `.gite/assets/logo.svg` at build time via `rsvg-convert -w 768` (fastfetch image logos only accept bitmaps and never parse SVG; the PNG is produced by `pkgs.runCommand` into the store, so the SVG stays the single source); `width: 26` / `height: 13` character cells keep the mark square (cell height ≈ width × 2), and `padding` stays top 1 / right 2. sixel needs terminal support — foot 1.17+ works, while kitty / wezterm speak a different graphics protocol and will show only the info column. The first cut used `pkgs.rsvg-convert`, which does not exist in nixpkgs 26.05 (eval failed with `attribute 'rsvg-convert' missing`); it now uses `pkgs.librsvg`, whose `mainProgram` is exactly `bin/rsvg-convert` (librsvg 2.62.4)
- **Power actions now searchable in anyrun** (`home/common/anyrun.nix`, `docs/shortcuts{,_en}.md`): a new `powerEntries` set writes four `.desktop` files into `~/.local/share/applications/` via `xdg.dataFile` (`power-{lock,logout,reboot,shutdown}.desktop`, Chinese `Name`/`Comment`, standard freedesktop `Icon` names), so the Mod+Space applications plugin can find 锁屏 / 注销 / 重启 / 关机 directly; the Mod+P `powermenu` is unchanged and both routes coexist. Lock still uses `desktop.lockCommand` (same source as the keybind and powermenu), logout runs `sh -c "loginctl terminate-user $USER"`, and reboot/shutdown go through `pkgs.systemd`'s `systemctl`. The inclusion rules were verified against v25.12.0 sources: `plugins/applications/src/scrubber.rs` scans `$XDG_DATA_DIRS/*/applications` first and then overrides with `$XDG_DATA_HOME` (falling back to `~/.local/share`), keeps only `Type=Application`, includes entries when `NoDisplay` is absent but skips `true`, takes the title from `Name` and the description from `Comment`; the handler in `plugins/applications/src/lib.rs` strips `%f`/`%u`-style field codes and hands the whole string to `sh -c`. `xdg.dataFile` lands in `xdg.dataHome` and is an unconditional `home.file` in HM's `modules/misc/xdg.nix`, so it does not depend on `xdg.enable`. The Exec quoting moved from single to double quotes — the Desktop Entry spec only recognises double quotes and backslash escapes, and single quotes are not stripped by spec-compliant launchers. Each entry also sets `Keywords` (semicolon-separated with a trailing semicolon, e.g. `reboot;restart;`); the applications plugin's fuzzy matcher scores `Name` / `Comment` / `Keywords`, so the Chinese titles are reachable with English terms too. Also fixed two stale header comments ("default is still rofi" and "the power menu still uses rofi -dmenu")
- **Version scheme written into the flake.nix header** (`flake.nix`, `home/common/niri.nix`, `home/common/niri-config.nix`): the convention that used to live only in habit is now an explicit rule block — `v0.1.NN` ⇔ NixOS `26.NN`, where the second segment *is* the pinned release generation and not a repo patch counter (`26.05` is written `v0.1.5`, without a leading zero); this version pins `nixos-26.05` → `v0.1.5`, and the next generation is `nixos-26.11` → `v0.1.11`; NixOS ships on a May / November cadence, so neither 26.04 nor 26.10 is a release generation and `v0.1.4` / `v0.1.10` are absent; `v0.1.1`–`v0.1.3` are tags created before this rule existed and map to no generation. The block also declares itself the single source of truth, with document headers only referencing it. The same pass disambiguated `26.04` from `26.05`: niri uses a year-month version scheme, so `26.04` is niri's own version (`geometry-corner-radius` since niri 0.1.6, `background-effect` since niri 26.04) and those mentions keep `26.04` — only the `cornerRadius` description in `niri.nix` and the window-corner comment in `niri-config.nix` gained an explicit `niri` qualifier so they cannot be misread as a nixpkgs generation. The genuine error was "flake 锁定的 nixpkgs 即 26.04" in `niri-config.nix`: the pinned nixpkgs generation is `26.05` (which is what ships niri 26.04), now corrected

#### Docs
- **`docs/shortcuts{,_en}.md`**: one lock row added to both the Niri and Hyprland tables (`Mod + Escape` / `Super + Escape`, noting `apps.lock` can be set to `null` and that DMS hosts use a different command); the power-menu paragraph now lists four entries and states that the command comes from `desktop.lockCommand`, shared with the shortcut, without hyprlock / swaylock
- **`docs/{customize,faq,architecture,glossary}{,_en}.md` — lock screen and focus-follows-mouse documented**: the customization quick reference gains two rows plus a new section 6 explaining `desktop.lockCommand` as an overridable option (derived from `desktop.shell`, shared by `Mod + Escape` / `Super + Escape` and the rofi power-menu entry, with no hyprlock / swaylock) and that `niri.focusFollowsMouse` / `hyprland.followMouse` stay off by default and are enabled in `home/hosts/<host>.nix` (example `home/hosts/demo.nix:49`; hosts generated by `install.sh` write neither option); the FAQ Hyprland / Niri answer gains a pointer; the architecture system-module table documents `desktop.lockCommand`, the `rofi.nix` power menu now lists four entries, both WM module rows state their defaults, and the desktop configuration example gains `lockCommand` with an explanatory bullet; the glossary adds "lock screen", "lock command" and "focus follows mouse"
- **`docs/shortcuts{,_en}.md` — Rofi launcher command and appearance synced**: the launcher rows in both the Niri and Hyprland tables now carry the full `-p '搜索' -mesg 'Enter 启动 · Esc 取消'` command; the Rofi section's appearance line moves from "900px / 8 lines / input bar and mode switcher on the left" to "720px / 6 lines / left column keeps only the search card, mode tabs hidden, scrollbar on overflow", the overlay values follow to `0.88` / `0.92`, and it notes that hiding the tab strip still leaves `kb-mode-next` / `kb-mode-previous` for switching and that `-p` / `-mesg` do not affect the power menu's `-dmenu`
- **`docs/{shortcuts,architecture,customize}{,_en}.md` aligned with the anyrun launcher**: both launcher rows in the shortcut tables now read `anyrun` (`spawn-sh "anyrun"` / `hl.dsp.exec_cmd("anyrun")`), noting that the old `rofi -show drun …` command only applies with `launcherBackend = "rofi"`; the "Rofi Launcher" section is renamed "Launcher" and split into anyrun (default: 720px, 30% down the screen, icon + name + next-line description, `applications` plugin, no `-p` / `-mesg`) and rofi (fallback: the previous appearance / wallpaper background / overlay / modi text), with the power menu moved to its own paragraph stating it always runs through `rofi -dmenu` regardless of backend; the architecture `home/common` tree gains `anyrun.nix` and `anyrun/` (three config files), the module table gains an `anyrun.nix` row, and the `default.nix` / `lite.nix` import lists mention anyrun; the customization quick reference gains a "swap the launcher / turn off anyrun descriptions" row and section 6 documents `launcherBackend` (anyrun by default, explicit `apps.launcher` wins), the `hide_description` toggle and the `y` position in `config.ron`
- **`docs/{architecture,shortcuts}{,_en}.md` headers now state the version scheme**: the architecture header grows from "kept in sync with flake.nix" to "pins NixOS 26.05; rule `v0.1.NN` ⇔ NixOS `26.NN`"; the shortcuts header (the historical drift point, once a minor version ahead of the flake) moves from a bare version number to "pins NixOS 26.05; version scheme defined by the flake.nix header comment". Neither page holds the rule on its own any more, so it cannot drift again
- **`docs/glossary{,_en}.md` — three style rules added**: the definition of the version-to-generation binding (the second segment is the generation, not a patch counter); the single explanation for gaps in the sequence (neither 26.04 nor 26.10 is a release generation, hence the missing `v0.1.4` / `v0.1.10`, and `v0.1.1`–`v0.1.3` predate the rule); and where the rule lives (the flake.nix header comment)
- **`docs/CHANGELOG{,_EN}.md` — release node and version convention**: the top convention changes from "when the version number stays the same, open a dated section" to "the version follows the pinned NixOS generation, is frozen within a generation, and dated sections continue while frozen"; the missing `## [v0.1.5] - 2026-12-24` release heading and a one-line summary are restored (versions after v0.1.0 previously had dated sections but no release node)

### 2026-12-24

#### Changed
- **Project version bumped to `v0.1.5`**: the `# Version` header in `flake.nix` follows to `v0.1.5`; `docs/architecture{,_en}.md` states the version explicitly again with a note that it must match the `flake.nix` header; `docs/shortcuts{,_en}.md` headers were corrected from the drifted `v0.1.1` to `v0.1.5` (they were one minor version ahead of the flake's `v0.1.0`)

#### Removed
- **Deleted the installation-guide HTML pages** (`hl4w-install/index.html`, `hl4w-install/index_en.html`, and then the whole `hl4w-install/` directory including its leftover empty subdirectories): the pages were frozen at the 2026-12-17 "three install options" state and had drifted from the code — they still documented Option 3 (`install-disk.sh` / disko), "legacy BIOS unsupported", `configType = "hyprlang"` and the manual `wowtype-config --add-to-group` step, and their `setup-disk.sh` flag table was missing `-f` / `-r`. Installation docs now have a single Markdown source
- **Removed `scripts/setup-direnv.sh` / `setup-direnv_en.sh` and the Makefile `setup-direnv` target**: a full-repo check confirmed nothing ever called it — `install.sh` / `setup-disk.sh` / `update.sh` / `clean.sh` never reference it, no script invokes `make`, and the repo has no CI at all (`.gitea/` contains only issue templates, no workflows). Its premise did not hold either: `flake.nix` exports no `devShells`, so `.envrc`'s `use flake` has nothing to load, and the declarative `programs.direnv.enable` hook the script's comments relied on does not exist in `home/` or `modules/`. `.envrc` and the `.direnv/` entry in `.gitignore` are kept
- **Cleaned up the remaining direnv leftovers**: deleted the root `.envrc` (its only content was `use flake`, which has nothing to load since `flake.nix` exports no `devShells`), and dropped the `# Direnv` / `.direnv/` / `.envrc.local` lines from `.gitignore`
- **Deleted the `Makefile`**: a full-repo check found no real dependency — no script under `scripts/` invokes `make` (every `make` hit is the English verb in a comment), `.gitea/` has no workflows, and `flake.nix` / `home/` / `modules/` never reference it; only the README table added in the previous round mentioned it, and that table is gone too. The trade-off is losing the `make build/switch/update/clean` shortcuts — the equivalent commands are plain `nix build` / `nixos-rebuild switch` / `nix flake update` / `nix store gc`

#### Docs
- **New `docs/getting-started{,_en}.md`**: the installation entry point, organised as "how to use this page / before you start / which path to choose / Path A fresh install / Path B existing NixOS / quick VM trial / verifying the install / must-do after the first login / where to look when it fails (triage by stage) / common misconceptions / next steps". It absorbs what only the HTML had: prerequisites (NixOS 26.05, x86_64 only, UEFI required, disk ≥ 20 GiB, online for the whole install + `nmtui` for Wi-Fi, root shell), the complete `setup-disk.sh` flag table (`-T/-W/-S/-e/-y/-f/-r` with defaults), and the recovery paths for a failed cleanup re-check and for "the install died halfway — `wipefs -a` and re-run"
- **README (CN/EN)**: documentation table gains "Getting Started" and "Glossary" rows; the installation section is compressed to the two shortest paths plus a link to the new page, keeping the UEFI-boot and login-password warnings. The "comparing the two options" table and the `disk.device` note moved into the new page
- **`docs/demo{,_en}.md`**: the three hypervisor walkthroughs jumped from "one-shot installer" straight to "reboot and verify", skipping the install itself. Added the missing `cd /mnt/etc/nixos && sudo nixos-install --flake .#demo` and `reboot`, and relabelled the old "Deploy" step as "redeploy after later config changes"; the English page now uses `setup-disk_en.sh`
- **README prose drops the version number**: `NixOS 26.05 ISO` → `NixOS ISO (current nixpkgs stable)`, so the body no longer names a release; the status badge still shows `NixOS-26.05`
- **`docs/faq{,_en}.md` installation chapter aligned with the code**: `sudo ./scripts/setup-disk.sh` → `sudo bash ./scripts/setup-disk.sh` (both scripts are committed with mode `100644` and no exec bit); the bogus "validated by `nix flake check`" claim is gone (the script actually runs `nix eval --raw …toplevel.drvPath`, with a 120s timeout and warnings only; `nix flake check --no-build` runs only after an interactive confirmation); "clones again over the old repo" now reads "`git pull --ff-only` when `.git` already exists"; the prompt list is complete (11 steps including the initial login password) and no longer claims the script deploys; the `-y` example gains `-Q` (a new host aborts without it); the `//` comment in the `desktop.shell` snippet became `#`
- **`docs/migration{,_en}.md`**: step 4 no longer asks users to rewrite `device` to an LVM path — `nixos-generate-config` emits `/dev/disk/by-uuid/…`, and `/dev/vg/root` is just another name for the same logical volume, so rewriting would break a working config; steps 7 and 8 were the same `nixos-rebuild switch` and are merged; steps 2/3 get the same `sudo bash` and prompt-order fixes
- **`docs/architecture{,_en}.md`**: "efi → systemd-boot, bios → grub" now reads "the bios branch is shadowed by the plain `grub.enable = false` in `modules/boot/default.nix`, so only UEFI actually works"; the `fileSystems` sources are split between `hosts/demo/` (`disk-*.nix`, by-label) and real hosts (generated `hardware-configuration.nix`, by-uuid); the initial-install commands gain `bash` and the call chain now follows `install.sh`'s real order
- **`templates/host-template/configuration.nix`**: gains the `password` field (`install.sh` always writes it — plaintext when given, `null` otherwise; omitting it leaves the new account locked as `!`); the confusing "Path A / Path B" naming is replaced with "script (recommended) / by hand"; the README pointer now targets `docs/getting-started.md` Path B
- **Install steps collapsed into Getting Started**: the duplicated walkthroughs in faq / migration / architecture are reduced to a command skeleton plus a link to [Getting Started](getting-started_en.md); the flag tables and triage are maintained in one place only
- **Comment syntax and version wording unified**: the remaining `//` pseudo-comments in faq{,_en} (theme switching, mirror lists, the Qt package-prefix comparison, the input-method env-var self-check) became `#`; architecture{,_en} no longer states `v0.1.1` in its header (it conflicted with `flake.nix`'s `v0.1.0`) and now points at the `flake.nix` header comment instead, so the two cannot drift again
- **`docs/glossary{,_en}.md`**: the version-format rule now uses the placeholder `vX.Y.Z` instead of a concrete `v0.1.0`, keeping the "lowercase `v` + three segments" convention while preventing the example from being read as the current version
- **`docs/faq{,_en}.md` — missing Chinese section added**: the Chinese page now carries the "How do I customize my shell?" section that only the English page had (shared settings in `home/common/shell.nix`, per-host overrides under `home/hosts/`), so both pages have the same section count
- **`docs/CHANGELOG.md` — release heading restored**: the Chinese page was missing `## [v0.1.0] - 2026-12-01` and its summary (the English page had it); release boundaries now line up. `docs/architecture.md`'s directory tree now expands `host-template` into `configuration.nix` on two lines, matching the English page (all 34 headings correspond 1:1; the remaining line-count gap comes entirely from English paragraph wrapping)
- **`docs/architecture{,_en}.md` — wallpaper attribution corrected**: the wallpaper directory and Noctalia's `wallpaper.directory` are now described as "delivered by `home.file` at activation time" instead of "seeded by HM activation" (`home/common/shell.nix:21-22`), with the option definition pinned to `home/common/shell-noctalia.nix:31`
- **`docs/getting-started{,_en}.md` — calibrated and expanded**: the encryption prompt condition now reads "asked only when neither `-y` nor `-e` is passed; with a non-terminal stdin the read hits EOF and the script proceeds unencrypted" — `setup-disk.sh` only sets `NON_INTERACTIVE` from `-y` and has no TTY detection. "Next steps" changed from 3 bullets to a 9-row "what you want to do → where to go" index covering the FAQ sections, `shortcuts`, `hardware-compatibility`, `architecture`, `migration` and `CHANGELOG`, and the English page's cross-language links to `faq.md` / `demo.md` were fixed
- **README{,_en} — quick-reference label on Installation**: states explicitly that flags and prompt details are authoritative in Getting Started, and the Path A password note now mentions that a non-interactive run (`-y`) must pass `-Q` / `INITIAL_PASSWORD` or the script aborts

- **New `docs/customize{,_en}.md` customization guide**: task-oriented answers for after the install — "how changes take effect / add a command-line tool (five locations, including trying it with `nix shell` first) / add a GUI app (prerequisite: the host's `home/hosts/<host>.nix` must import `apps.nix`; demo and `server` hosts do not) / run a background service (three locations for pre-login system services vs post-login `systemd.user.services`, the minimal `lib.mkOption` + `lib.mkIf` skeleton, and an explicit note that this repo never uses `mkEnableOption`) / change the default editor (`editor.nix` + `git.nix` + `shell.nix` move together) / add something to one host only (the three criteria for making an option plus `mkDefault`/`mkForce` precedence)". README{,_en} and architecture{,_en} document tables gain both pages, and the "Next steps" index in getting-started{,_en} gains a row pointing at it
- **`docs/faq{,_en}.md` consolidated**: the old "entry point quick-reference" table, package-layer table, Docker steps and package code samples are reduced to a three-line pointer, with the Docker details moved into section 3 of the customization guide. Removing those tables also removed statements that no longer matched the code: `system.packages` (the real option is `environment.systemPackages`) and user-level packages being "controlled separately by `home-manager switch`" (this repo exports no `homeConfigurations`). Bluetooth now uses the real option `hardware.bluetooth.enable`, noting that `modules/hardware/bluetooth.nix` is imported only by `laptop` hosts generated by `install.sh`. The font section is kept
- **`docs/architecture{,_en}.md`: "Package Classification" table removed**: it duplicated the module tables and the former FAQ table, and was a hand-copied snapshot of a package list. It is now a single pointer to the customization guide, so the package list is maintained once, in the code

- **Desktop combination verification status marked in the docs**: the README component table, the path-selection text in `getting-started` and the quick reference in `customize` now state, per combination, that Niri + Noctalia and Niri + DMS are verified on real hardware while Hyprland + Noctalia and Hyprland + DMS are usable but unverified, and that the `hyprland-config` / `niri-config` checks under `lib/checks` are static validation only (`Hyprland --verify-config`, falling back to `luac -p` in the sandbox), not a runtime verification

> Note: the usage docs for the Makefile and `setup-direnv.sh` existed only briefly today (a README table plus an architecture "local development environment" section) and were removed together with both entry points in the same day, so they are not listed as additions — the final docs contain no Makefile / direnv content.

### 2026-12-22

#### Removed
- **Removed the disko install path** (deleted `lib/disk-layout.nix`, `scripts/install-disk.sh`, `scripts/install-disk-bootstrap.sh`, `scripts/lib/nix-cache{,_en}.sh`; dropped `diskoConfigurations` and `hostsWithDisk` from `flake.nix`): the declarative install kept failing on real hardware around LVM / leftover state and `builtins.getFlake` evaluation (`unexpected end-of-file`), and the flow had **never completed a full run**. The install path is now script-based (`setup-disk.sh`) only, leaving a single partitioning implementation to maintain
- **`disk.*` back to runtime duties** (`modules/hardware/disk-layout.nix`): dropped the disko-only `layout` / `vgName` / `lvSwapName` / `lvRootName` / `minSizeGiB` options and the LVM swap derivation. What remains is `device` / `espSize` / `rootFsType` / `swapMode` (`none`/`swapfile`) / `swapSize` / `bootMode` / `labelPrefix` / `encrypted`, scoped to "derive boot loader and swapfile"
- **`--skip-hardware` removed from `install.sh` / `install_en.sh`**: it only existed to let the disko flow skip hardware probing before partitioning; with the sole consumer gone, the flag and its help text are removed
- **Docs**: README (CN/EN) drops the Option C chapter and the comparison table goes from three columns to two; architecture (CN/EN) replaces the disko chapter with a "disko is not used" note that keeps the `disk.*` boundary explicit

#### Features
- **Weak-network hardening** (`NIX` array in `install.sh` / `install_en.sh`): now always passes `--option connect-timeout 60 --option download-attempts 5`. With the default 15s connect timeout, wowtype's github tarball fails after five retries on a weak network, surfacing as an eval error
- **Offline override via `WOWTYPE_SRC=/path`** (`install{,_en}.sh` + `setup-disk{,_en}.sh`): replaces the flake input with `--override-input wowtype path:$WOWTYPE_SRC`. Flake inputs are cached by `narHash`, so a curl'd tarball is not recognised; only `--override-input` makes a pre-download effective. `setup-disk.sh` carries the same override into the printed `nixos-install` command, so neither stage touches github; docs note that `sudo env WOWTYPE_SRC=...` is required because `sudo` resets the environment
- **Fixed `setup-disk_en.sh` calling the wrong script**: it invoked `./scripts/install.sh` (Chinese prompts) and now calls `./scripts/install_en.sh`
- **Install-time LAN cache** (`scripts/lib/nix-cache{,_en}.sh` new; wired into `scripts/install-disk.sh`): Option C previously neither wrote `/etc/nix/nix.conf` nor passed any `--option` to `nixos-install`, so **every download went to `cache.nixos.org`** and the LAN cache was never used. The config is now injected **before the first nix download** (LAN cache, Chinese mirrors, signing key) and the daemon is restarted, covering `nix eval` / `nix run nixpkgs#disko` / `nixos-install`. A failed write is fatal, so the install cannot silently degrade into the very slow path. The library reuses the overlayfs `rm -f` (whiteout) + tmpfs fallback to work around the read-only Live ISO root (`Read-only file system`)
- **flake nixConfig switched to append semantics** (`flake.nix`): `substituters` → `extra-substituters`, plus a new `extra-trusted-public-keys`. Replace semantics silently discard a user's own caches (corporate cache, other cachix caches); append semantics only adds ours after theirs. The comment also states that both settings only apply with `accept-flake-config`, and that during installation the substituters actually come from `/etc/nix/nix.conf`
- **Value sources kept in sync in three places**: `flake.nix` `nixConfig.extra-*`, `scripts/lib/nix-cache.sh`, and the inline copy in `scripts/setup-disk{,_en}.sh`. The latter writes the config **before** cloning the repo, when `scripts/lib/` does not exist yet and cannot be sourced, so it stays inline with an explicit "must stay in sync" note

#### Docs
- `docs/architecture{,_en}.md` `nixConfig` samples updated to `extra-substituters` + `extra-trusted-public-keys`, with a note that flake config requires `accept-flake-config` and that installs actually use `/etc/nix/nix.conf`

### 2026-12-17

#### Features
- **Generic disk install options** (`modules/hardware/disk-layout.nix`, new): desktop-agnostic `disk.*` options (`device` / `espSize` / `rootFsType` / `swapMode` / `swapSize` / `bootMode` / `labelPrefix` / `minSizeGiB` / `encrypted`) that `mkDefault`-derive bootloader (efi → systemd-boot, bios → grub) and swapfile settings. The `device` description recommends `/dev/disk/by-id/...`, falls back to `/dev/disk/by-path/...` for virtio disks without a serial, and limits `/dev/vda` to throwaway VMs
- **disko declarations for installation** (`lib/disk-layout.nix` new; `flake.nix` gains a `disko` input and a `diskoConfigurations` output): a pure function turns `disk.*` into `disko.devices` — ESP + root for EFI, root only for BIOS, with fixed partition names `<labelPrefix>-BOOT` / `<labelPrefix>-ROOT`. The output iterates `hostNames`, emits only for hosts that declare `disk.device`, and skips the rest with `lib.warn` (same style as `lib/checks` for non-desktop hosts)
- **Generic install script** (`scripts/install-disk.sh`, new): `install-disk.sh <host>` reads the device from eval, lists candidate disks (filtering `TYPE≠disk` / `RM=1` / `TRAN=usb`), verifies the typed device matches the config, enforces a minimum size, re-checks `/mnt` mounts, swap and `wipefs -n`, scans for `by-partlabel` name collisions, diffs `lsblk` snapshots before/after, requires typing `ERASE <device>`, then runs `disko --mode destroy,format,mount` + `nixos-install`

- **Option C entry point fixed** (`scripts/install-disk.sh` rewritten + `scripts/install-disk-bootstrap.sh` added): previously the repo was cloned to `/mnt/etc/nixos` and then used as `FLAKE_DIR` — a chicken-and-egg problem, since that directory only exists after disko formats and mounts. Now: `FLAKE_DIR` is derived from `$0`; a guard rejects a repo located under `/mnt`; `git add -A` runs before every `nix eval`; a missing host config triggers interactive skeleton generation (reusing `install.sh`) plus `hosts/<h>/disk.nix`; after disko the script runs `nixos-generate-config --root /mnt`, `git add`, and copies the repo to `/mnt/etc/nixos`; and `RESUME=1` skips disko when partitions already exist. Entry shape now matches Option A: `curl -o` + `sudo bash`
- **Filesystem labels** (`lib/disk-layout.nix`): disko's filesystem type has no `label` option and `mkfs` does not set a label automatically, so `extraArgs = [ "-L" "nixos" ]` (root) and `[ "-n" "BOOT" ]` (ESP; vfat uses `-n`) are passed explicitly to match the runtime `by-label` references in `disk-*.nix`. Without them, a machine installed via `install-disk.sh` would fail to mount root in stage-1
- **Three deploy paths documented** (README / architecture, CN + EN): Option A `setup-disk.sh`, Option B `install.sh`, Option C `install-disk.sh` (disko), with a comparison table (who partitions / who provides `fileSystems` / root identity / rollback) and an explicit statement that Option C does not affect A or B

#### Docs
- README (CN/EN) restructured so all three install options share a "① fetch → ② run → ③ finish" layout: Option A now uses `sudo bash setup-disk.sh` (curl saves the file as 644, so `chmod +x` is unnecessary); Option B keeps `git clone` and gains a finishing note `sudo chown -R "$USER" ~/nixfiles` (`install.sh` has no `SUDO_USER` awareness, so running it under sudo leaves root-owned files and later `git add/commit` by the normal user fails with permission denied); Option C numbering aligned with the other two
- Docs swept: left-over `chmod +x` + `./script` invocations in `hl4w-install/index{,_en}.html`, `docs/demo.md`, `docs/architecture{,_en}.md` and the README quick start are now `sudo bash`; sample combos updated from `hyprland + dms` to the current defaults `niri + noctalia`; **fixed the bogus `-c` flag** — the install pages used `setup-disk.sh -c` ("skip encryption"), which the script does not have; the real flag is `-e/--crypto` to enable LUKS2 (unencrypted by default), and both the example and the flag table were corrected

#### Notes
- Step A covers the install side only: runtime `fileSystems` still come from `modules/hardware/disk-auto.nix` / `disk-*.nix` (`by-label`), the evaluated result of `nixosConfigurations.demo` is unchanged, and neither `install.sh` config generation nor `setup-disk*.sh` was touched

### 2026-12-16

#### Features
- **Focus-follows-mouse** (both niri and Hyprland): `home/common/niri-config.nix` gains `focusFollowsMouse` / `focusFollowsMouseMaxScroll` and conditionally emits `input { focus-follows-mouse max-scroll-amount="…" }` (**never `outputs-only`** — that field does not exist in the pinned niri version); `home/common/niri.nix` exposes `niri.focusFollowsMouse` (default `false`) / `niri.focusFollowsMouseMaxScroll` (default `"0%"`); `home/common/hyprland.nix` adds `hyprland.followMouse` (int, default `0`) mapped to `input.follow_mouse`. The two are semantically different (niri is a boolean, Hyprland is 0/1/2/3), so they are deliberately kept as separate options
- **Mouse side-button navigation in nemo** (`home/common/apps.nix` + `modules/desktops/desktop.nix`): `dconf.settings."org/nemo/preferences".mouse-use-extra-buttons = true`, with `programs.dconf.enable = true` on the system side. niri does not consume unbound `MouseBack`/`MouseForward`, so `BTN_SIDE`/`BTN_EXTRA` reach the application untouched
- **Immediate eval validation after install.sh generates a host config** (`scripts/install.sh` / `install_en.sh`): the validation block now runs a single-host `nix eval … system.build.toplevel.drvPath` with `timeout 120s`, `< /dev/null`, `--option accept-flake-config true` and `--no-write-lock-file`; stderr is passed straight through so download progress is visible, **timeouts (124/137) are reported separately from failures**, and neither aborts the install. The whole-repo check is demoted to an optional prompt and gains `--no-build` (avoids pulling niri/Hyprland closures on the live ISO)
- **foot terminal config** (`home/common/foot.nix`): HM `programs.foot.settings` with JetBrainsMono Nerd Font size=14, `pad=8x8`, beam cursor without blinking, and a `colors-dark` palette derived from `desktop.accentHex`. Note the cursor colour lives under `[colors-dark] cursor=` — the `[cursor]` section has no `color` key

#### Refactors
- **flake checks split into `lib/checks/`** (`default.nix` / `niri.nix` / `hyprland.nix`): the hand-maintained copy of generator arguments is gone; the checks now consume Home Manager's real output (`xdg.configFile."niri/config.kdl"` / `"hypr/hyprland.lua"`), supporting `.text` / `.source` and multiple users. niri runs `niri validate`; Hyprland primarily runs `Hyprland --verify-config` (0.47+ ships its own schema parser) and falls back to `luac -p` (Lua syntax only, **warns but passes**). `lib/niri-check-args.nix` is deleted and the `checks` output in `flake.nix` is now a single line
- **Non-desktop host guard in `lib/checks`** (`lib/checks/default.nix`): probing switched to `nixosConfigurations.<host>.options.desktop.windowManager.isDefined` (`isDefined` does not force the value); when undefined it emits a `lib.warn` and skips that host's desktop checks. This removes a latent bug where any server host (which does not import `modules/desktops/desktop.nix`) made the entire `nix flake check` fail
- **`desktop.windowManager` / `desktop.shell` are now mandatory** (`modules/desktops/desktop.nix`): defaults removed, replaced by `assertions` using `options.*.isDefined` (**reading `options`, never `config`**, otherwise the native error fires first). Missing values produce a readable message with example values. install.sh, the template, demo and check-combos.sh all set them explicitly, so nothing else is affected
- **`switch-home` removed from the Makefile**: this repo exports no `homeConfigurations`, so `home-manager switch --flake .#user@host` can never work; "update only the user environment" is the same command as `switch`. The target and the `USER` variable are gone, and `HOST` now defaults to `demo` instead of `desktop` (which is not a host in this repo)

#### Bug Fixes
- **initrd failing to mount root, landing in emergency mode** (`modules/hardware/disk-{qemu,sata,vmware-nvme}.nix`): the three disk modules hardcoded `1=root / 2=/boot / 3=swap`, which is the exact reverse of what `setup-disk.sh` creates (`1=ESP(vfat) / 2=root(ext4)`). After installing and then rebuilding from a fresh clone, the placeholder `hardware-configuration.nix` carries no `fileSystems`, so these `mkDefault` guesses took effect: `/` pointed at the ESP and `/boot` at the root partition, and stage-1 could not mount anything. All three now use `by-label` (`/dev/disk/by-label/nixos`, `/dev/disk/by-label/BOOT`, matching the labels `setup-disk.sh` writes and independent of vda/sda/nvme), the bogus `swapDevices` entries are dropped, and `disk-auto.nix` gains an assertion that `/`'s fsType must not be `vfat`, so this class of mistake fails at rebuild time instead of at boot
- **Noctalia colour output path fixed**: version 4.7.6 reads `$XDG_CONFIG_HOME/noctalia/` (not `quickshell/noctalia/`); `wallpaper-color.sh` / the wallpaper watcher now write `colors.json` atomically with the 16 MD3 `m*` keys, hot-reloaded by Noctalia's FileView + watchChanges
- **Hyprland session startup parity**: fcitx5 starts with `-d` and the polkit agent is started via `hl.on("hyprland.start")`; niri ignores XDG autostart, so it uses `spawn-at-startup "fcitx5" "-d"`
- **setup-disk.sh dying at "create data partition"** (`scripts/setup-disk.sh`): `parted … mkpart primary "${EFI_SIZE_MIB}MiB}" 100%` had one extra `}`, so the argument expanded to `512MiB}` and parted rejected it. Combined with `set -euo pipefail`, the script stopped exactly between "wipe done, ESP created" and "data partition created" on every run, which from the outside looks like "the disk gets wiped but can never be formatted again". The English script never had the typo, so the two had silently diverged
- **Post-cleanup re-check in setup-disk** (`scripts/setup-disk.sh` / `setup-disk_en.sh`): a new `verify_disk_clean()` asserts the target disk has no mount points, no active swap and no leftover signatures (`wipefs -n`). On failure it prints the actual holders from `fuser -vm` and exits, instead of carrying leftovers into parted/mkfs and failing there with `device or resource busy` (when the disk is already half-wiped)
- **New `-f, --force-reformat`** (`scripts/setup-disk.sh` / `setup-disk_en.sh`): means "I know the disk holds data, wipe it" — it skips the wipe confirmation and additionally runs `sgdisk --zap-all` to clear a leftover backup GPT header (a common leftover when a previous install was interrupted, which makes `mklabel`/`mkpart` fail). It is independent of `-y` (which only controls prompting) and it does **not** skip the post-cleanup re-check

#### Docs
- **Mandatory desktop options propagated** (`architecture` / `faq` / `README` / `templates/host-template` / `hl4w-install/index*.html`, both languages): all "defaults to hyprland / dms" wording replaced with "required (no default)", examples switched to `niri` / `noctalia`, and the `-W` / `-S` tables on the hl4w-install pages updated accordingly
- **architecture (zh/en)**: file tree and checks section now describe the `lib/checks/` split and the `Hyprland --verify-config` primary path with its `luac` fallback; disk module descriptions changed from `/dev/vda1/vda2/vda3` to by-label

### 2026-12-15

#### Features
- **SDDM + sddm-astronaut theme configurable** (`modules/desktops/sddm.nix`): Replaces hardcoded `pkgs.sddm-astronaut` with `pkgs.sddm-astronaut.override { embeddedTheme; themeConfig; }` (native package override). Adds 7 new `desktop.sddm.*` options overridable per host: `variant` (10 variants: astronaut / cyberpunk / black_hole / purple_leaves / hyprland_kath, etc.), `background` (defaults to `desktop.wallpaperPath`), `fontSize`, `locale`, `dateFormat`, `blur`, `formBackground`
- **Catppuccin Mocha theme unified** (`modules/desktops/unified-theme.nix` + `modules/desktops/theme-options.nix` + WM/HM modules): System-level accentHex default changed from `#3584e4` (Adwaita blue) to `#cba6f7` (Catppuccin Mauve), inactiveHex from `#3d3d3d` to `#313244` (Catppuccin Surface0). Hyprland/Niri/Kwgt all consume `desktop.accentHex` from theme-options
- **Niri config split into Home Manager module** (`home/common/niri-config.nix`): Split from the combined Hyprland+Niri `niri.nix`. KDL config (spawn-at-startup, keyboard layout, workspaces, window rules) managed independently

#### Refactors
- **modules/system/default.nix slimmed down** (+215/-287 lines): Stripped miscellaneous options; focus now on Nix engine config + three-layer substituters/trusted-public-keys dispatch (flake outputs → specialArgs → system default.nix → options)
- **home/common/cli.nix cleaned up**: +88/-98 lines, grouped by tool, each with purpose and selection rationale
- **hosts/demo/configuration.nix synced with home/hosts/demo.nix**: shell=noctalia, windowManager=niri, inputMethodEngine=pinyin, wallpaperColor.enable=false

#### Exploratory attempts (rolled back)
- Shell-native greeter (noctalia-greeter / dms-greeter replacing SDDM) could not boot on VMware — wlroots DRM seat chain permission issues (`/dev/tty0` VT switch, seatd socket, logind session owner). Rolled back to SDDM; physical machine validation deferred
- Shell-owns-wallpaper (Noctalia/DMS Shell built-in wallpaper rendering replacing hyprpaper) rolled back together with the Shell greeter exploration

#### Removed
- **LAN binary cache 10.3.2.91:5000** (`flake.nix` + `ensure_nix_conf_cache()` across 4 scripts): nix-serve cannot produce `.narinfo.sig` signatures; the trusted-substituters workaround added too much complexity. To add a custom mirror, prepend one line to `flake.nix` `nixConfig.substituters`

### 2026-12-14

#### Features
- **install_en.sh补齐 +214 lines — full feature parity with install.sh** (`scripts/install_en.sh`): The English version had fallen behind across 6 functional modules — `-Q/--password` CLI + `INITIAL_PASSWORD`, `HOST_EXISTS` / `PREBUILT_HOST` detection, `detect_preset_password()`, interactive password twice-confirmation, `patch_desktop_options()` (supports both dot-access and block Nix styles), and password field writing inside configuration.nix. Skeleton diff CN 521 lines / EN 404 lines → now feature-identical; only comments/messages differ in language
- **setup-disk_en.sh partition-refresh logic aligned with CN** (`scripts/setup-disk_en.sh`): The English version was missing `partx -d "$DISK"` (wipe whole disk first); sysfs interface unified from per-disk bitmap (`echo "-pnum" > partition`) to per-partition node (`echo 0 > "$p/partition"`); Bash group command `{ ...; } 2>/dev/null || true` synced so sysfs Permission denied errors on QEMU live ISO are swallowed silently
- **Unified FAQ quick-reference table** (`docs/faq.md` / `_en.md`): Merged "How do I add packages?" and "How do I enable Docker?" into a single 16-row "Add / modify features entry point quick-reference" — users look up "I want to do X" → "edit this file, write this Nix option". Covers 4 package tiers (system / user CLI / desktop GUI / dev LSP) + 12 feature toggles (Docker / Libvirt / WM switch / Shell switch / fonts / input method / NVIDIA / Bluetooth / WiFi / printer). Each entry writes out what NOT to edit (e.g. "NOT virtualisation.nix") to avoid mkDefault pitfalls
- **Docker enable standalone section** (`docs/faq.md`): Previously scattered across CHANGELOG, configuration.nix comments, and virtualisation.nix comments. Unified in one place with explicit guidance: "don't edit virtualisation.nix (that's mkDefault false for host override — edit hosts/<host>/configuration.nix, two lines, demo already has enable = false, change to true)"
- **README quick-start adds `lsblk` disk identification** (`README.md` / `README_en.md`): setup-disk.sh wipes the target disk — first run `lsblk -o NAME,SIZE,MODEL,TYPE`. Example output distinguishes QEMU HARDDISK (pick it) from USB Flash Drive (don't pick, it might be the installer)
- **Non-changelog docs drop "NixOS 26.05" prose version references** (12 .md files, +30/-30 lines): CHANGELOG.md keeps history, but architecture / faq / migration / glossary / hardware-compatibility all write plain `NixOS`, `Home Manager`, `nixpkgs`. Git branch names `nixos-26.05` / `release-26.05` and ISO filename `nixos-minimal-26.05.iso` preserved
- **architecture.md synced to repo reality** (`docs/architecture.md` / `_en.md`): Directory tree adds hardware-configuration.nix, theme-options.nix, theme-niri.nix, demo.md / demo_en.md; Flake config section expanded from subtitle "Global Configuration (nixConfig)" to "(nixConfig + outputs)" — documents dual definition of substituters + trusted-public-keys (trusted-public-keys is a restricted setting, flake's nixConfig dispatch is ignored by Nix), adds LAN local cache http://10.3.2.91:5000 (previously missing entirely), full trusted-public-keys list; module tables add theme-options.nix (desktop.theme/accentHex/inactiveHex) and theme-niri.nix (KDL append + deep-merge principle)

#### Bug fixes
- **All shell scripts force LF line endings** (`.gitattributes` + 14 .sh files auto-fixed): Windows autocrlf=true produced CRLF in the working tree, causing `bad interpreter: bash^M` on Linux. `.gitattributes` adds `*.sh eol=lf` / `*.nix eol=lf` — any platform clone yields LF-only
- **setup-disk.sh / setup-disk_en.sh QEMU live ISO sysfs Permission denied** (~line 340): Bash redirection trap — `[ -w ] && echo 0 > file 2>/dev/null || true` lets the shell open the file before echo runs; the kernel rejects the write so stderr happens at shell level (2>/dev/null doesn't catch it). Fixed with `{ [ -w ... ] && echo 0 > file; } 2>/dev/null || true` group command swallowing all stderr

### 2026-12-13

#### Bug fixes
- **Script defaults aligned from hyprland/dms to demo preset niri/noctalia** (`scripts/install.sh` / `install_en.sh` / `setup-disk.sh` / `setup-disk_en.sh`): 4 changes — PREBUILT_HOST fallback in install.sh, option order in setup-disk.sh prompt_choice (niri #1), Enter default in all case menus, help examples. Users can still explicitly pick hyprland/dms

#### Documentation
- **demo.md fully updated to Chinese** (`docs/demo.md`): Previously only demo_en.md existed; Chinese version now covers Hypervisor install guides (QEMU / VMware SATA+NVMe / VirtualBox) and the "Install Script Behavior Matrix" (setup-disk.sh / install.sh × prebuilt host × new host × patch scenarios — 8 rows)

#### Code quality
- **All shell scripts pass `bash -n` syntax check**: 14 scripts exit 0

### 2026-12-12

#### Features
- **setup-disk.sh auto-skips interactive prompts for prebuilt hosts** (`scripts/setup-disk.sh`): HOST_TYPE / WM / SHELL / POLKIT prompts moved from BEFORE repo clone to AFTER clone; new `SKIP_PRESET_HOST_PROMPTS` detection — when hosts/$HOSTNAME exists and no `-f`, all 4 prompts skipped with explicit info message "Skipping host-type/wm/shell prompts for prebuilt host"
- **install.sh interactive mode skips HOST_TYPE / WM / SHELL / POLKIT prompts** (`scripts/install.sh`): PREBUILT_HOST triggers automatic inherit from repo config; explicit `-T/-W/-S/-P` still honored (triggers patch_desktop_options below)
- **install.sh patches prebuilt host desktop options instead of silently ignoring CLI values** (`scripts/install.sh`): New `patch_desktop_options()` function — when SKIP_CONFIG_GEN=true AND user passed `-W/-S/-P`, surgically sed-only those desktop.* lines in configuration.nix; all other demo preset tweaks (enableInputMethod=false, docker=false, etc.) preserved untouched. Supports both Nix styles (dot-access and block)
- **install.sh / setup-disk.sh auto-detect preset password** (`scripts/install.sh` / `install_en.sh` / `setup-disk.sh` / `setup-disk_en.sh`): `detect_preset_password()` greps `hosts/$HOSTNAME/configuration.nix` for `password = "xxx"` (non-null, non-empty), auto-fills, skips both interactive password prompts. Priority: env var INITIAL_PASSWORD > preset password > interactive prompt. Demo host has `password = "demo"` → zero password input end-to-end

#### Documentation
- **demo.md adds "Install Script Behavior Matrix"** (`docs/demo.md` / `demo_en.md`): setup-disk.sh / install.sh × prebuilt vs new host × patch vs rewrite × skip vs interactive — 8-row full coverage table

### 2026-12-11

#### Features
- **LAN local binary cache (10.3.2.91:5000) as substituters #1** (`flake.nix`): Millisecond hits on internal hosts. trusted-public-keys adds LAN cache signing key. Both nixConfig and outputs locations updated

### 2026-12-10

#### Features
- **Unified 4-combo desktop shell autostart** (`home/common/hyprland.nix` / `home/common/niri.nix`): Hyprland uses Lua callback `hl.on("hyprland.start")` → `hl.exec_cmd(shellBin)` (official recommended path — `exec-once` has a known bug where spawned processes cannot be killed and require `killall name -9` or a backgrounding script). Niri uses native KDL top-level `spawn-at-startup "shellBin"`. No longer depends on `shell-noctalia-autostart.nix` XDG autostart — on Hyprland the `.desktop` files are dead entries because SDDM forks Hyprland without activating `xdg-desktop-autostart.target`; DMS has the same problem with `programs.dms-shell.enable`'s `wantedBy=graphical-session.target`
- **New `desktop-options.nix` pure option definition** (`modules/desktops/desktop-options.nix`): Two enum options `windowManager` / `shell` registered only via `flake.nix` → `home-manager.sharedModules`, so HM modules (hyprland.nix / niri.nix) can read `config.desktop.*`. NixOS modules keep their own inline registration inside `desktop.nix`. Two independent module systems = no cross-system merge; enum's simpleMerge (`if conf == null then def else conf`) is safe — no recursion, no `head()` call
- **Demo default combo changed to Niri + Noctalia** (`hosts/demo/configuration.nix` / `home/hosts/demo.nix`): originally inherited `windowManager="hyprland"`, `shell="dms"` from desktop.nix defaults; now explicitly overridden to `niri` + `noctalia`. HM imports switched from hyprland.nix + theme-hyprland.nix to niri.nix
- **`shell-noctalia-autostart.nix` no longer imported by any host** (file still in repo pending VM validation, will be cleaned in a separate commit); `install.sh` / `install_en.sh` Noctalia case block removed

#### Code Quality
- **COMMIT_MSG.txt workflow switched to git reset + rm**: accidentally committed COMMIT_MSG.txt twice; first amend+force push was blocked by safety policy. Now use `git reset HEAD COMMIT_MSG.txt` before `git commit` to unstage, then `Remove-Item` to delete after

#### Documentation
- **architecture.md / architecture_en.md bumped to v0.1.1**: tree view gained desktop-options.nix entry, demo description updated to Niri + Noctalia, hyprland.nix/niri.nix module descriptions document the shell autostart mechanism, flake.nix code block shows desktop-options.nix in sharedModules
- **shortcuts.md / shortcuts_en.md bumped to v0.1.1**

#### Bug Fixes
- **Hyprland/Niri HM modules cannot read `config.desktop.shell`**: HM's `config` is HM's own options tree (`config.wayland.windowManager.hyprland.*`); NixOS-layer `desktop.shell` is not in there. Fix: register desktop-options.nix into HM sharedModules so the HM module system gains its own `config.desktop.shell` enum option (default "dms"). Host-level overrides flow through the HM config tree. Two independent enum simpleMerge = zero crash risk

#### Lessons Learned (resolved footguns)
| Error | Root Cause | Fix |
|---|---|---|
| `expected a list but found a string: "#3584e4"` | `lib.types.attrs` merge recurses into subkeys calling `filterAttrsByKey` → `head()` on a string | Drop `lib.types.attrs` option entirely — don't define attrset types |
| `cannot coerce partially applied primop substring to a string` | `builtins.substring` is 3-arg primop; only 2 args given → Nix returns a partially applied function | Use `builtins.substring 1 6 hex` (all 3 args) |
| `expected a list but found a string: "#3584e4"` (2nd time) | `builtins.tail` is for lists, not strings | Reverted to `builtins.substring 1 6 hex` |
| `attribute 'windowManager' missing` | After removing sharedModules, HM module system has no `config.desktop.*` | Register desktop-options.nix into sharedModules (enum type — safe) |

### 2026-12-08

#### Bug Fixes
- **SDDM theme fails to load** (`modules/desktops/sddm.nix`): original `theme = "breeze"` was wrong — `pkgs.kdePackages.breeze` is a Plasma style package (installs to `share/plasma/plasmastyles/`), not an SDDM theme. SDDM themes must live under `share/sddm/themes/<name>/`. Fix: switch to `pkgs.sddm-astronaut` (modern minimal style, path `themes/sddm-astronaut-theme/`, theme option set to `"sddm-astronaut-theme"`), and inject `qtmultimedia` / `qtsvg` / `qtvirtualkeyboard` via `extraPackages` to satisfy greeter QML module dependencies
- **Niri KDL parse failure — entire config rejected** (`home/common/niri.nix`): three consecutive parse errors narrowed down the root cause: ① `workspace-strip {}` — Niri has no built-in workspace strip (that is waybar/ags territory); ② `border {}` / `font {}` as top-level nodes — in Niri both `border` and `focus-ring` are sub-blocks of `layout {}`, and `font {}` does not exist at all (font is controlled via GTK/Qt env vars); ③ `focus-workspace-by-index` / `move-column-to-workspace-by-index` dispatcher names wrong, plus parameter format (`"10%"` should be `"+10%"` / `"-10%"`)

#### Features
- **Niri keybind rewrite — Hyprland physical key parity**: from 9 to 22 binds, covering workspace scroll, preset column widths, maximize column, consume/expel, column-to-workspace-up/down; dispatcher names verified against Niri upstream default-config.kdl and Rust Action enum
- **Noctalia shell autostart for both Hyprland and Niri**: new `home/common/shell-noctalia-autostart.nix` (XDG autostart `.desktop`), one module covers both WMs since both natively support XDG autostart
- **Rofi launcher key moved from Super+R to Super+Space** (Hyprland and Niri synchronized); in Niri the now-free Mod+R goes to `switch-preset-column-width`

#### Defaults Changed (opt-in)
- **Docker disabled by default**: `modules/services/virtualisation.nix` `docker.enable` flipped from `mkDefault true` to `mkDefault false`; `"docker"` group removed from `install.sh` / `install_en.sh` / host-template `extraGroups`; enable with `virtualisation.docker.enable = true` + add `"docker"` back to user groups
- **setup-disk.sh encryption is opt-in**: LUKS2 was on by default; now off by default with interactive prompt ("Enable disk encryption?", y/n) and new flag `-e / --crypto`

#### Code Quality
- **Uniform confirm prompt format**: all 8 scripts (install/setup-disk/setup-direnv/clean, CN+EN) `confirm()` function prompts unified to lowercase `(y/n)`

## [v0.1.0] - 2026-12-01
> First community release. Phase 1 refactoring complete: auto-discover hosts, install.sh no longer modifies tracked files, preset demo host, simplified module hierarchy.

### 2026-12-03
- **Demo hypervisor-aware disk auto-detection** (`modules/hardware/disk-auto.nix` + `hosts/demo/configuration.nix`): Split fileSystems out of hardware-configuration.nix into 3 per-hypervisor modules — `disk-qemu.nix` (`/dev/vda*`), `disk-sata.nix` (`/dev/sda*`, also reused by VirtualBox), `disk-vmware-nvme.nix` (`/dev/nvme0n1p*`). disk-auto.nix uses `builtins.readFile` on DMI (`/sys/class/dmi/id/*`) + `builtins.pathExists` on `/dev/{vda,sda,nvme0n1}` **at Nix eval time** to pick the correct module. Priority: DMI marker > device path > fallback disk-qemu.nix. On real hardware, `nixos-generate-config` generates a full `hardware-configuration.nix` that overrides disk-auto.nix
- **VirtualBox hypervisor support**: disk-auto.nix gained DMI keywords "VirtualBox"/"Oracle"/"innotek", reuses disk-sata.nix (VirtualBox defaults to SATA → `/dev/sda*`); hardware-configuration.nix gained vboxvideo/vboxguest/vboxsf kernel modules; `modules/services/virtualisation.nix` added `virtualisation.virtualbox.guest.enable = mkDefault true` (Guest Additions — time sync, clipboard, auto-resize)
- **Why can't fileSystems use mkDefault?** NixOS `fileSystems` is purely evaluated at build time (unlike qemu-guest-agent, which is late-bound by a runtime systemd service). disk-auto.nix is "the last moment before runtime" to decide
- **Replaced nemo + nemo-extensions with nemo-with-extensions aggregate** (`home/common/apps.nix`): nixpkgs has no top-level `nemo-extensions` attribute; `nemo-with-extensions` pulls in nemo + fileroller/gtkhash/media-columns/renamer etc. automatically
- **Added keepassxc / vscodium** (`home/common/apps.nix`): Password manager + VSCodium editor (open-source VS Code)
- **Full document audit + demo adaptability guide** (`README_en.md` + `docs/architecture_en.md`): Quick Try section now has a hypervisor support table (VMware SATA/NVMe, VirtualBox, QEMU/KVM, Proxmox) + a "scenarios NOT recommended" list (Hyper-V/Xen/bhyve, bare-metal, LVM/LUKS, ARM). Architecture tree updated with disk-*.nix entries; outputs section explains the "why not mkDefault" trade-off

### Added
- **Preset demo host** (`hosts/demo/configuration.nix` + `home/hosts/demo.nix`): A fresh clone works out of the box with `nix flake check` / `nix build .#nixosConfigurations.demo`. QEMU/VMware generic hardware (vmwgfx + virtio + modesetting), Hyprland + SDDM + Fcitx5 + WowType + Catppuccin + minimal apps (foot / rofi / nemo-with-extensions / evince / loupe / firefox / keepassxc / vscodium). Username `demo`, declared via `home-manager.users.demo = import ../../home/hosts/demo.nix` inside the host config
- **QEMU Guest Agent module** (`modules/hardware/qemu-guest-agent.nix`): Paired with existing VMware open-vm-tools, both use `lib.mkDefault true` for hypervisor auto-detection
- **Automatic host discovery** (`flake.nix`): `nixosConfigurations` enumerates all subdirectories under `./hosts` (excluding `common/`) via `builtins.readDir`, then `lib.foldl'` builds the attribute set. Creating `hosts/<host>/configuration.nix` is enough — **flake.nix must not be edited**
- **install.sh hostname validation** (`scripts/install.sh` / `install_en.sh`): HOSTNAME validated against `^[a-z0-9-]+$` immediately after being determined. Invalid input (e.g. `Bad_Host`) errors out with a clear message
- **secrets README rewritten** (`secrets/README.md`): States explicitly that the first release ships with **no secrets**, all modules evaluate correctly without any. Covers both agenix and sops-nix integration with full step-by-step procedures (flake input + NixOS module + encryption). `.gitignore` already excludes `secrets/*.age` and `secrets/*.key`
- **Hardware compatibility table** (`docs/hardware-compatibility.md` / `_en.md`): Derived exclusively from hardware modules that actually exist in the repository. Covers GPUs (Intel integrated / AMD integrated & discrete / NVIDIA RTX 30/40 / VMware / QEMU / modesetting), audio, networking, Bluetooth, storage, VM guest agents, and firmware. Each entry tagged Verified / Theoretical / Not supported with the corresponding module path and known limitations. README document index updated accordingly
### Changed
- **User declarations sunk to each host** (`hosts/common/default.nix` + `hosts/*/configuration.nix` + `flake.nix`): Deleted the hardcoded `USERNAME = "youruser"` placeholder from flake.nix, the hardcoded `users.users.youruser` block from hosts/common/default.nix, and the hardcoded `home-manager.users.${USERNAME}` from mkHost. Each host's `configuration.nix` now declares `users.users.<name>` + `home-manager.users.<name> = import ../../home/hosts/<name>.nix` itself. install.sh no longer sedits any tracked file
- **install.sh completely rewritten** (`scripts/install.sh` / `install_en.sh`): All `sed` commands (flake.nix USERNAME, home/common/git.nix userName/email, targets directory youruser replacement) removed. Deleted `awk` on flake.nix (auto-discovery makes host insertion obsolete). Deleted `nix flake lock` step (flake.lock is committed, users don't need to refresh it). Hardware config generation failure downgraded from `error exit 1` to `warn` (per-machine private, users decide whether to commit). git add stages only `hosts/$HOSTNAME` + `home/hosts/$HOSTNAME.nix` + optional `hardware-configuration.nix`
- **`home/common/git.nix` placeholders made `mkDefault`** (`home/common/git.nix`): `userName = "Your Name"` / `userEmail = "your.email@example.com"` / `signing.key = "your-gpg-key-id"` / `signByDefault = true` all changed to `lib.mkDefault`. install.sh appends `programs.git.settings.user.name/email = lib.mkForce ...` when generating `home/hosts/$HOSTNAME.nix` — no more sediting home/common/git.nix
- **NVIDIA drivers disabled by default** (`modules/hardware/nvidia.nix`): `enable = lib.mkDefault false`, enable after hardware detection. Supports both open-kernel-module (RTX 40+) and proprietary paths
- **Generic GPU drivers** (`hosts/common/hardware-common.nix`): Added `services.xserver.videoDrivers = lib.mkDefault [ "vmwgfx" "virtio" "modesetting" ]` covering VMware / QEMU / physical machine fallback. Host-specific modules override after hardware detection
- **`.gitignore` un-ignores `flake.lock`**: Lock file is committed so `nix flake check` verifies version consistency directly
- **Version bumped** (`flake.nix` description comment `v0.0.6` → `v0.1.0`)
### Removed
- **Entire sed-on-tracked-files scheme**: flake.nix, home/common/git.nix, hosts/common/default.nix, modules/services/virtualisation.nix are no longer touched by install.sh
- **`fcitx5-rime` addon from `modules/input-method/default.nix`** (already gone from the WowType integration; confirmed clean)
- **`imports = [ ./hardware-configuration.nix ]` from all three host configuration files** (file doesn't exist in the repo; hardware capability comes from hardware-common.nix + host-level modules; real-machine hardware config is generated locally by install.sh and not committed)
- **`nix flake lock` as an install step**: With flake.lock committed, users on fresh clone don't need to refresh it before first build

### 2026-12-04 (demo slim mode + script hardening + disk module consolidation)

#### Added
- **`home/common/lite.nix`** (demo slim home config): imports only shell.nix, fastfetch.nix, rofi.nix, cli.nix, git.nix; skips dev-lsp, editor, pywal, wallpaper-watcher, input-method (~200MB). Replaces old `home/common-lite.nix` path
- **`modules/hardware/disk-auto.nix`** rewritten hypervisor detection: dual probe (DMI keywords + `/dev` device paths), fallback to `disk-qemu.nix`; returns attrset `{ imports = [ diskPath ]; }` instead of bare import
- **`modules/hardware/disk-sata.nix`** (renamed from `disk-vmware-sata.nix`): shared SATA template for both VMware and VirtualBox
- **`modules/hardware/disk-qemu.nix` / `disk-sata.nix` / `disk-vmware-nvme.nix`**: all wrapped in `lib.mkDefault true` so hardware-configuration.nix always takes precedence
- **setup-disk.sh hardened**: enforced interactive password prompt (two confirmations + non-TTY error), piped to install.sh via `INITIAL_PASSWORD` env var; every cleanup step wrapped with `timeout`; wipe sequence: swapoff → umount -R → vgchange -an → cryptsetup luksClose → wipefs -a → dd 1MiB GPT header → `parted` partitioning → partprobe → `partx -d` brute-force kernel partition table refresh; EFI partition auto-scaled by disk capacity (10GiB+: 512MiB, 2-10GiB: 256MiB, 512MiB-2GiB: 128MiB, <512MiB: 32MiB)
- **install.sh `-Q/--password` and `-f/--force`**: password enforced (while loop) for new hosts, optional for updates; preserves existing host config by default (SKIP_CONFIG_GEN=true), requires explicit `-f` to overwrite; `_escape_nix_string` escapes password values

#### Changed
- **demo/configuration.nix slimmed**: added `desktop.enableInputMethod = false` (drops WowType+fcitx5+Catppuccin ~200MB), added `virtualisation.docker.enable = false` (drops Docker ~200MB), `extraGroups` drops docker group, initial `password = "demo"`; import path switched to `../../modules/hardware/disk-auto.nix`
- **home/hosts/demo.nix**: imports `../common/lite.nix` (not `../common/default.nix`), home.packages = foot + rofi + nemo only
- **modules/desktops/desktop.nix**: `desktop.enableInputMethod` is now a `lib.mkOption` (bool, default=true); input-method/default.nix uses `lib.mkIf config.desktop.enableInputMethod` to skip the entire module
- **modules/services/virtualisation.nix**: added `virtualisation.virtualbox.guest.enable = lib.mkDefault true` (VirtualBox Guest Additions); `virtualisation.docker.enable` wrapped in `lib.mkDefault`
- **All guest agent packages wrapped `lib.mkDefault true`**: qemu-guest-agent.nix and virtualisation.nix guest tools all use `lib.mkDefault true` (no-op on non-matching hypervisors)
- **home/apps.nix**: `nemo` → `nemo-with-extensions` (aggregate package)

#### Fixed
- **disk-auto.nix bugs**: all bare `any` → `lib.any`, all bare `_` → lambda `needle:`; returns attrset `{ imports = [ diskPath ]; }` not bare `import diskPath`
- **All .nix files stripped of UTF-8 BOM**
- **Full md documentation sync**: glossary version v0.0.6 → v0.1.0, demo slim-mode notes, disk-sata.nix naming unified, script flags (-f/-Q, setup-disk.sh interactive password) documented

### 2026-12-02 (First community build verification)
> Silas ran install.sh + nix flake check on a real NixOS machine. Five option path bugs and the flake.nix scope issue surfaced. All fixed, demo host builds, flake.lock committed.

#### Added
- **`flake.lock` committed** (commit `ed87ea0`): Pins nixpkgs `nixos-26.05` (`9aa1957`), home-manager `release-26.05` (`8427ce8`), wowtype `release`. Fresh clone users get zero-refresh `nix flake check` / `nix build`

#### Fixed
- **`services.qemuGuest` path** (`modules/hardware/qemu-guest-agent.nix`): Original `services.qemu-guest-agent.enable` (hyphenated) **does not exist** on NixOS 26.05 — correct path is camelCase `services.qemuGuest.enable`. The NixOS module file is named `qemu-guest-agent.nix` but registers the option path as camelCase; I extrapolated from filename
- **flake.nix checks output scope** (`flake.nix`): Original `checks = ... nixosConfigurations.${name} ...` inside `in { ... }` block referenced a sibling attrset member. Nix attrset members are evaluated **in parallel** and can't see each other. Fix: hoist foldl' result into let-bound `nixosConfs`, both `nixosConfigurations` and `checks` reference the let variable
- **`demo.nix` missing `lib` formal arg** (`home/hosts/demo.nix`): Function signature `{ pkgs, config, ... }:` had no `lib`, but L15-16 used `lib.mkForce "Demo User"` / `lib.mkForce "demo@example.com"` to override git defaults → `undefined variable 'lib'`
- **install.sh missing fi** (`scripts/install.sh` L630-659): 4-level nested if-else-fi where the `command -v nixos-generate-config` if-block lacked its closing `fi`, so L653's `else` had no matching `if` → bash `unexpected token 'else'` syntax error. install_en.sh was correct
- **install.sh generated configuration.nix missing `./hardware-configuration.nix` import** (both scripts): Hardware config generation (`nixos-generate-config`) was attempted but imports only left a comment saying "user should add manually". Real-host build failed with `fileSystems does not specify your root file system`. Fix: unconditionally write `./hardware-configuration.nix` with detailed comment
- **`trusted-public-keys` restricted setting** (`flake.nix`): `nixConfig.trusted-public-keys` is a restricted setting for non-trusted users; Nix outputs `Ignoring the client-specified setting` on every run (not an error, but annoying). Keys still flow through outputs let → `specialArgs.nixTrustedPublicKeys` → `modules/system/default.nix` `nix.settings.trusted-public-keys` (system-level, non-restricted)

#### Reverted
- **`programs.zsh.oh-my-zsh` → `ohMyZsh` was wrong** (`home/common/shell.nix`): Wrong analysis assumed hyphens in attrpath segments are illegal identifiers, but Nix **auto-quotes hyphenated segments as string keys** (`a.b-c.d` ≡ `a."b-c".d`). HM 26.05's official option path IS `programs.zsh.oh-my-zsh` (see HM manual options page and `modules/programs/zsh/plugins/oh-my-zsh.nix`). Silas's build errored with `ohMyZsh does not exist, did you mean oh-my-zsh?` — reverted immediately and confirmed the rule

#### Changed
- **install.sh / template imports first line**: Both install scripts and `templates/host-template/configuration.nix` now unconditionally write `./hardware-configuration.nix` as second import (after `../common/default.nix`), with detailed comment explaining fileSystems/swap/UUID are per-machine unique hardware info
- **demo host annotated to intentionally omit hardware-configuration.nix**: It's a VM-generic config, `nix flake check` does syntax+option validation only without hardware assertions; real hosts (install.sh-generated) always import it

## [v0.0.6] - 2026-11-26
### Added
- **Integrated the WowType smart pinyin input method** (`flake.nix` + `modules/input-method/default.nix`): new flake input `wowtype = github:Gloridust/WowType/release` with `inputs.nixpkgs.follows = "nixpkgs"` so it shares the system's fcitx5 and the addon cannot drift from the framework version. Installed as a fcitx5 engine via `i18n.inputMethod.fcitx5.addons` and added to `environment.systemPackages` to expose `wowtype-config` / `wowtype-check` / `wowtype-show`. WowType offers sentence input, partial-word candidates, typo tolerance, abbreviated pinyin, mixed Chinese/English, offline voice input, emoji, translation, double-pinyin and more; its 890k-word lexicon ships with the package and runs fully locally. **Run `wowtype-config --add-to-group` once to enable it** (it writes `~/.config/fcitx5/profile`, a runtime state file not managed declaratively by this repo), then `fcitx5 -r` or log in again; it can also be added manually in the Fcitx 5 config tool
- **Rofi background follows the current wallpaper** (`home/common/pywal.nix` + `home/common/rofi.nix` + `home/common/rofi/config.rasi` + 4 wallpaper scripts): `config.rasi` now `@import`s `~/.cache/current_wallpaper.rasi` for `@current-image` and paints it via `background-image: @current-image` on the mainbox. The variable file is generated in three places: (1) `pywal.service` after color extraction at login (the whole flow was refactored into a `writeShellScript` instead of the previous long ExecStart concatenation); (2) `wallpaper-watcher` after detecting a wallpaper change and re-extracting; (3) manual `wp-color`. The rasi content is `* { current-image: url("/path", height); }` (matching `wallpaper.sh` in gitea-nixfiles25 — local absolute path, scaled by height). `rofi.nix` adds an activation fallback writing `* { current-image: none; }` when the file is absent, so a missing `@import` target never triggers rofi's `Failed to import`
- **Rofi launcher config** (`home/common/rofi.nix` + `home/common/rofi/config.rasi`): Previously the repo only installed `pkgs.rofi` with no theming at all. Ported from `home/rofi/config.rasi` in gitea-nixfiles25: Catppuccin Mocha palette, 900px wide, 10px rounding, 2px accent border, horizontal two-column layout (input bar + mode switcher on the left, 8-line list on the right), hover-to-select, `drun` + `run` modi, Papirus-Dark icons. Three improvements over the original: (1) the original copied files imperatively via `home.activation`'s `cp -rf configs/* ~/.config/rofi/` — now installed declaratively with `xdg.configFile`; (2) dropped the `@import`s of `~/.config/settings/rofi-font.rasi`, `rofi-border.rasi`, `~/.cache/current_wallpaper.rasi` and `~/.cache/wal/colors-rofi-pywal` (missing targets make rofi log "Failed to import" and leave color variables undefined), inlining font, border and palette instead; (3) switched the font from the uninstalled Fira Sans to the already-installed JetBrainsMono Nerd Font and fixed the original file's mojibake
- **`powermenu` power menu script** (`home/common/rofi.nix`): Generated with `writeShellScriptBin`; `rofi -dmenu` offers Log out / Reboot / Shut down, running `loginctl terminate-user`, `systemctl reboot` and `systemctl poweroff` respectively
- **Custom fastfetch config** (`home/common/fastfetch.nix`, new module): Generates a JSONC config (fastfetch's native format, comments allowed) via `xdg.configFile."fastfetch/config.jsonc"`. Contents: built-in NixOS logo, ` ➜ ` key separator, module order title / os / host / kernel / uptime / packages → wm / de / shell / terminal → cpu / gpu / memory / swap / disk(`/`) → localip / locale / datetime / colors, grouped with `break`. Registered in `home/common/default.nix` imports
- **Show fastfetch on the first terminal in zsh** (`home/common/shell.nix`): Added a fastfetch invocation in `programs.zsh.initContent`. Display timing is gated by the `$XDG_RUNTIME_DIR/.fastfetch-shown-$(id -u)` stamp file — that directory is created per login session by logind and wiped on logout, so only the **first** terminal window after each login prints system info; later windows and nested subshells stay clean. The `fastfetch` package was already installed via `home/common/cli.nix`; this only adds the display logic, silently skipping when the command is absent

### Changed
- **Installer now shallow-clones the config repo** (`scripts/setup-disk.sh` / `setup-disk_en.sh`): `git clone "$REPO_URL" .` became `git clone --depth 1 "$REPO_URL" .`. The install stage only needs the latest working tree ( `install.sh` never reads commit history and the Nix flake only requires files to be tracked), so a shallow clone cuts download time and disk usage considerably on slow networks; `git pull --ff-only` still works normally on a shallow clone afterwards; the clone commands shown in README, `docs/`, the install pages `hl4w-install/*.html` and `wallpapers/README.md` were likewise updated to include `--depth 1`
- **Rofi wallpaper background now uses a blurred copy** (`home/common/pywal.nix` + 4 wallpaper scripts + `home/common/cli.nix`): Following `home/hypr/scripts/wallpaper.sh` in gitea-nixfiles25, after color extraction an extra `~/.cache/blurred_wallpaper.png` is produced (`magick` with `-resize 75%` then `-blur 50x30`) and `@current-image` points at it, so wallpaper details no longer interfere with list text; if `magick` is missing or fails it falls back to the unblurred original. `home/common/cli.nix` now installs `imagemagick` (the scripts rely on the `magick` command; inside `pywal.service` the absolute `${pkgs.imagemagick}/bin/magick` path is used so no service PATH is needed)
- **Semi-transparent overlay added to the rofi wallpaper background** (`home/common/rofi/config.rasi`): With the wallpaper as the raw background, list text was hard to read over light areas. Now `background-image: @current-image` moved from the mainbox to the `window` layer, the `mainbox` overlays `rgba(30, 30, 46, 0.72)`, and `inputbar` / `button` overlay `rgba(24, 24, 37, 0.85)`. rofi paints the window background image first and child background colors after, so this produces a real translucent dimming — putting `background-color` and `background-image` on the same element would let the image cover the translucent color and defeat the overlay
- **`programs.neovim.extraLuaConfig` renamed to `initLua` in HM 26.05** (`home/common/editor.nix`): Evaluation warned *The option `programs.neovim.extraLuaConfig' ... has been renamed to `programs.neovim.initLua'*. Switched to `initLua` (content still lands in `~/.config/nvim/init.lua`; `sideloadInitLua` is off, so it's a real init.lua rather than a `--cmd dofile` sideload). `extraConfig` was **not** renamed in this release and still carries the Vimscript settings

### Fixed
- **`bat` config used non-existent flags** (`home/common/editor.nix`): Running bat failed with `error: unexpected argument '--showFileNames' found`. HM's `programs.bat.config` renders each key verbatim as `--<key>=<value>` (boolean `true` becomes a value-less switch) and does not convert camelCase to kebab-case, so `showFileNames` / `showGitChanges` / `showLineNumbers` were passed as bat flags — none of which exist. Fixed by using real bat options: `style = "numbers,changes,header-filename"` (line numbers, git change markers and the filename header respectively), with `paging` / `decorations` written as string values because they take an argument
- **`SUPER + P` power menu does not open** (`home/common/hyprland.nix` / `home/common/niri.nix`): The binding was `rofi -show powermenu`, but rofi has no built-in `powermenu` mode (its `modi` only include drun/run/window/ssh/filebrowser etc.), so it errors with *Mode powermenu is not found*. Now calls the new `powermenu` script. The app launcher also switched to `rofi -show drun -replace -i` (`-replace` avoids stacking duplicate instances, `-i` ignores case)
- **`home-manager` command missing after deployment** (`home/common/cli.nix`): The repo only imported HM as a NixOS module (`home-manager.nixosModules.home-manager`) and never installed the CLI into the user environment. Now installs `inputs.home-manager.packages.${system}.home-manager` — taken from the flake input rather than nixpkgs so it stays strictly in sync with the module version (verified that HM release-26.05 exposes `packages.<system>.home-manager`). **Note**: the flake exports no `homeConfigurations`, so activation/rollback should still use `sudo nixos-rebuild switch --flake .#<hostname>`; `home-manager switch` will fail with no matching output
- Verified `hyperfine`: already present in `home/common/cli.nix` (confirmed in nixpkgs 26.05 at `pkgs/by-name/hy/hyperfine`), no change needed

### Removed
- **Removed the oh-my-rime RIME configuration** (`flake.nix` / `home/common/input.nix` / `modules/input-method/default.nix`): WowType is now the sole Chinese input engine, so the `oh-my-rime` flake input, `home/common/input.nix` and the `fcitx5-rime` addon were removed; all docs and install pages updated accordingly

### Documentation
- **Docs synced with the Rofi module**: `docs/shortcuts.md` / `shortcuts_en.md` updated to the actual launcher and power menu commands, plus a new "Rofi Launcher" subsection (config file, appearance, modi, power menu implementation); `docs/architecture.md` / `architecture_en.md` add `rofi.nix` to the `home/common` tree and module table; `README.md` / `README_en.md` update the `home/common` directory listing
- **Docs synced with the fastfetch module**: `docs/architecture.md` / `architecture_en.md` add `fastfetch.nix` to the `home/common` tree and module table, and note the first-terminal display behavior in the `shell.nix` description; `README.md` / `README_en.md` update the `home/common` directory listing
- **`cli.nix` description now mentions the `home-manager` command** (`docs/architecture.md` / `architecture_en.md`)
- **Deployment commands in the docs corrected to match the integrated architecture**: every `home-manager switch --flake .#<username>@<hostname>` in `README.md` / `README_en.md`, `docs/shortcuts.md` / `shortcuts_en.md`, `docs/migration.md` / `migration_en.md`, `docs/faq.md` / `faq_en.md` and `docs/architecture.md` / `architecture_en.md` now reads `sudo nixos-rebuild switch --flake .#<hostname>` (this repo integrates Home Manager as a NixOS module and the flake exports only `nixosConfigurations`); `docs/faq.md` / `faq_en.md` gained a new Q&A explaining the error and the query-only role of the `home-manager` CLI; the same invalid commands also appeared in the `hl4w-install/index.html` / `index_en.html` install pages and were corrected too (including removal of the invalid `home-manager rollback`)
- **FAQ rollback guidance corrected**: `home-manager rollback` in `docs/faq.md` / `faq_en.md` does not exist in the integrated mode (HM has no standalone generations). The command was removed in favour of "user configuration (`home/`) rolls back with the system generation", keeping `home-manager generations` as a read-only query

## [v0.0.6] - 2026-11-11
### Added
- **VMware Workstation guest support** (`modules/services/virtualisation.nix`): Added `virtualisation.vmware.guest.enable = lib.mkDefault true` (open-vm-tools), providing vmtoolsd display auto-resize, shared clipboard, drag-and-drop and time sync for testing the desktop inside VMware VMs. The GL chain itself needs no changes: the kernel ships the `vmwgfx` module and `hardware.graphics.enable = true` provides Mesa (including the VMware svga Gallium driver), so Hyprland can use 3D acceleration directly — as long as "Display → Accelerate 3D graphics" is checked in the Workstation VM settings on the host. On non-VMware physical machines vmtoolsd exits on its own when no hypervisor is detected; the `mkDefault` can be overridden per host

### Documentation
- **Synced all docs to the Hyprland 0.55 Lua config and the new Neovim APIs**:
  - `docs/shortcuts.md` / `shortcuts_en.md`: rewrote the keybinding tables to match the actual config — "focus movement" corrected to "window movement" (the real dispatcher is `hl.dsp.window.move`); fullscreen changed from the invalid `Super + F11` to `Super + Shift + Return`; removed the commented-out fake-fullscreen row; mouse bindings corrected to `Super + left/middle/right`; added a Lua dispatcher column and the actual Niri keybindings (`Super + Shift + Return` terminal, `Super + D` launcher)
  - `docs/migration.md` / `migration_en.md`: added a "Hyprland 0.55 Lua Config Migration" section with a hyprlang → Lua syntax mapping table, an HM example, `hyprctl reload` / `hyprctl config -h` verification steps and rollback notes; extended "Hyprland Issues" with Lua error troubleshooting
  - `docs/architecture.md` / `architecture_en.md`: updated descriptions for `hyprland.nix` (Lua config), `theme-hyprland.nix` (nested-table merge), `editor.nix` (withPlugins + `vim.lsp.config`) and `dev-lsp.nix` (added Nix tooling); added `pywal.nix` to the tree; rewrote "Mouse Side Buttons" to the actual `settings.bind` + `{ mouse = true; }` form
  - `docs/faq.md` / `faq_en.md`: updated the Hyprland config format, config file location and Lua error troubleshooting
  - `docs/glossary.md` / `glossary_en.md`: added the canonical terms "Lua config", "dispatcher" and "workspace"
  - `README.md` / `README_en.md`: noted the Lua config format since Hyprland 0.55 in the feature list; updated the `home/common` directory description to `theme-gtk` / `theme-hyprland` / `pywal`

### Fixed
- **nvim-lspconfig deprecation warning: `require('lspconfig')` framework is deprecated** (`home/common/editor.nix`): The framework will be removed in nvim-lspconfig v3.0.0. All 5 servers' (nil_ls / clangd / gopls / pyright / rust_analyzer) `require('lspconfig').X.setup({...})` migrated to Neovim 0.11+'s built-in API: servers with custom settings use `vim.lsp.config('name', {...})` (default cmd/root_dir still provided by the nvim-lspconfig plugin on runtimepath), then a single `vim.lsp.enable({...})` activates them all. omnifunc is set automatically by Neovim on LspAttach, so the duplicated on_attach boilerplate (5×3 lines) was deleted
- **Missing Nix LSP binaries** (`home/common/dev-lsp.nix`): The `nil_ls` config existed for a while but `nil` / `nixpkgs-fmt` were never added to `home.packages` — installed now (the other server binaries clang-tools/gopls/pyright/rust-analyzer were already listed)
- **Neovim startup error `module 'nvim-treesitter.configs' not found`** (`home/common/editor.nix`): nixpkgs 26.05's `nvim-treesitter` tracks the upstream rewritten `main` branch, where the legacy `require('nvim-treesitter.configs').setup({ ensure_installed = ..., highlight = ... })` module was removed entirely. Since parsers are already installed by Nix via `withPlugins` (making `ensure_installed` unnecessary), highlighting now uses Neovim 0.12's built-in API: a FileType autocmd calling `pcall(vim.treesitter.start)`, silently skipping filetypes without a parser

## [v0.0.6] - 2026-11-10
### Fixed
- **Neovim startup error `E492: Not an editor command: require('nvim-treesitter.configs')`** (`home/common/editor.nix`): `programs.neovim.extraConfig` content is written to a Vimscript file (`init.vim`, loaded from `init.lua` via `:source`), but `require(...)` Lua code was mixed in directly — Vimscript doesn't know a `require` command. Fix: Vimscript settings stay in `extraConfig`; all Lua code (treesitter, LSP, autocmd) moved into `programs.neovim.extraLuaConfig`, whose content lands in `init.lua`'s Lua context. Also switched `nvim-treesitter` to `nvim-treesitter.withPlugins` (18 parsers installed via the nixpkgs binary cache) so `ensure_installed` won't try to download/compile parsers from github at first launch (unreachable from CN networks — same rationale as the nvim-cmp removal)
- **Removed/invalid keys in the Hyprland 0.55 Lua config** (`home/common/hyprland.nix` / `home/common/theme-hyprland.nix`): After the Lua migration `hyprctl reload` reported 4 errors. Fixes: `general.no_wallpaper` was removed in 0.55 (wallpapers are handled by hyprpaper) — deleted; `decoration.blur.new_windows` was removed in 0.55 (blur applies to new windows by default) — deleted; `general.col.*_border = "rgba(34, 197, 94)"` used an invalid color format — Hyprland only accepts hexadecimal `rgb(rrggbb)` / `rgba(rrggbbaa)`, not comma-separated decimals — changed to `rgb(16c55e)` / `rgb(475569)` (same colors)

### Added
- **`pywal.service` systemd user service** (`home/common/pywal.nix`): Generates a color scheme from the current wallpaper at login. Type `oneshot` with `RemainAfterExit=true`; tries `wal -R` to restore the previous scheme, falling back to `wal -i` from the current wallpaper. `wallpaper-watcher.service` depends on it via `Requires`/`After` so a color cache exists before the wallpaper watcher starts.

### Changed
- **Hyprland configuration migrated to the official 0.55 Lua format** (`home/common/hyprland.nix` / `home/common/theme-hyprland.nix`): Since Hyprland 0.55 the official config format is Lua — if `$XDG_CONFIG_HOME/hypr/hyprland.lua` exists, the sibling `hyprland.conf` is ignored entirely (hyprlang is only kept for 1-2 release cycles). Home Manager release-26.05's hyprland module natively supports `configType = "lua"` (writes `hyprland.lua` plus a `.luarc.json` pointing at the package's stubs), so `configType` changed from `"hyprlang"` to `"lua"` and the settings were rewritten per the official mapping rules:
  - Section config `general` / `input` / `misc` / `animations` collapse into a single `hl.config({ ... })` (`settings.config`); `decoration` and `general.col` are appended as nested tables by `theme-hyprland.nix`, relying on Home Manager's deep attrset merging
  - `bezier` → `hl.curve("overshoot", { type = "bezier", points = {{0.4, 1}, {0.2, 1}} })`; `animation = [ ... ]` → one `hl.animation({ leaf = ..., speed = ..., bezier = ... })` per entry
  - `windowrulev2` → `hl.window_rule({ name = ..., match.class = ..., float = true })`
  - `bind` → `hl.bind(key, dispatch)`: modifiers are now joined with `" + "`, and dispatchers use `hl.dsp.*` (`window.close` / `exec_cmd` / `window.move` / `window.resize` / `window.float` / `window.fullscreen` / `window.swap` / `focus`)
  - `bindm` is folded into `hl.bind` in 0.55, so mouse binds pass a third argument `{ mouse = true; }` (`window.drag()` / `window.resize()`)
  - The previously invalid `"SUPER, FULL, fullscreen"` (`FULL` is not a valid keysym) became `SUPER + SHIFT + RETURN` for fullscreen toggling
  - The 10 workspace 1-5 switch/move binds are now generated via `lib.concatMap`

### Fixed
- **Starship `git_status` used the non-existent `unstaged` key** (`home/common/shell.nix` + 4 wallpaper scripts): Interactive shells printed `[WARN] - (starship::config): Error in 'GitStatus' at 'unstaged': Unknown key (Did you mean 'modified'?)`. Starship's `git_status` module has no `unstaged` key; unstaged working-tree changes map to `modified`. Fixed `programs.starship.settings.git_status` in `shell.nix` and the generated starship templates in `scripts/wallpaper-color{,_en}.sh` and `scripts/wallpaper-watcher{,_en}.sh`; also removed the equally invalid `unmerged` key (Starship uses `conflicted` for conflicts)
- **`wallpaper-watcher.service` failed to start: `Unit pywal.service not found`** (`home/common/pywal.nix` + `home/common/wallpaper-watcher.nix`): `Requires = [ "pywal.service" ]` referenced a non-existent unit. The correct fix is to **define** `pywal.service` rather than remove the dependency. New `pywal.nix` defines the service and `wallpaper-watcher.nix` keeps its `After`/`Requires` dependency
- **Hyprland modifier written incorrectly: `SUPER S` → `SUPER SHIFT`** (`home/common/hyprland.nix`): The original `"SUPER, S, H, resizeactive, ..."` put `S` in the key position, so the dispatcher was parsed as `H`/`1` (one of the root causes of the earlier `Invalid dispatcher, requested "h"/"1"` errors). `S` is not a valid Hyprland modifier alias — the correct name is `SHIFT` — so these became `"SUPER SHIFT, H, resizeactive, ..."`: 4 resize binds, 5 move-to-workspace binds and 1 `swapnext`
- **Hyprland direction dispatchers require full names (`left/down/up/right`)** (`home/common/hyprland.nix`): After a successful build, Hyprland's runtime config errored with `Invalid dispatcher, requested "h"/"j"/"k"/"l"/"1" does not exist`. Hyprland 0.55+ changed `movefocus` direction arguments from short (`l/d/u/r`) to full names (`left/down/up/right`). Fixed 4 lines, e.g. `"SUPER, H, movefocus, l"` → `"SUPER, H, movefocus, left"`
- **`qutebrowser` marked insecure blocked evaluation** (`home/common/apps.nix`): Failed with `Refusing to evaluate package 'qutebrowser-3.7.0' ... because it is marked as insecure` (upstream reason: *Still accepts eMudhra TLS certs*). `qutebrowser` lives in `home/common/apps.nix` and goes through Home Manager's separate nixpkgs instance, so the permission is declared locally in that HM module (neither in `flake.nix` nor at the system level). Fix: added `nixpkgs.config.permittedInsecurePackages = [ "qutebrowser-3.7.0" ]`. The list matches `<name>-<version>` exactly, so it needs updating whenever qutebrowser bumps its version
- **Removed the Neovim completion plugin chain** (`home/common/editor.nix`): `nvim-cmp` / `cmp-nvim-lsp` / `cmp-buffer` / `cmp-path` are fetched from `github.com` as source, but neither `cache.nixos.org` nor the domestic mirrors carry binary caches for the new versions such as `vimplugin-cmp-nvim-lsp-0-unstable-2025-11-13`. Nix fell back to source download, curl timed out (4 retries, ~21s each), cascading into `neovim` → `home-manager-path` → `home-manager-generation` → `etc` → `nixos-system` failures. LSP capability is preserved (`nvim-lspconfig` kept; completion relies on Neovim 0.12's built-in `vim.lsp.omnifunc`)
- **`steam` commented out** (`home/hosts/desktop/default.nix`): Same reason as discord — steam is an unfree package and pulls large runtimes (Steam Runtime, redirected depots) from overseas CDNs, which frequently times out on mainland networks and cascades into `home-manager-generation` failures. Commented out, with a flatpak alternative documented
- **`i18n.extraLocales` missing charmap suffix broke `glibc-locales` build** (`modules/system/default.nix`): The build failed with `Error: unsupported locales detected: en_US.UTF-8 / zh_CN.UTF-8`. Each `extraLocales` entry must use the `locale/charmap` form (`en_US.UTF-8/UTF-8`); a bare `en_US.UTF-8` is rejected by glibc-locales' `supportedLocales` validation. The previous comment claiming "locale name only, no encoding part" was wrong; corrected to `zh_CN.UTF-8/UTF-8` and `en_US.UTF-8/UTF-8`. Dependent failures (`hm-session-vars.sh`, `hm_environment.d10homemanager.conf`) resolved together with the locale fix
- **`discord` download source unreachable from mainland China broke the build** (`home/hosts/desktop/default.nix`): Connections to `stable.dl2.discordapp.net` timed out (curl retried 4 times, ~21s each, then gave up), cascading into failures across `home-manager-path` → `activation-script` → `home-manager-generation` → `etc` → `nixos-system`. This is a network-environment issue, not a configuration error. Fix: removed `discord` from the desktop host's `home.packages` (kept an explanatory comment with alternatives: flatpak or the official AppImage)

## [v0.0.6] - 2026-11-09
### Fixed
- **`wayland.windowManager.niri` does not exist in HM release-26.05**: Verified the `modules/services/window-managers/` directory has `hyprland.nix` but no `niri.nix`. Rewrote `home/common/niri.nix` and `theme-niri.nix` to use `xdg.configFile."niri/config.kdl".text` to generate the KDL-format config directly (niri's native format); merged colors into `niri.nix` (KDL is a single file, can't be multi-module merged), deleted `theme-niri.nix`; updated `laptop.nix` imports
- **Desktop's hyprland / dms / kde-agent debugged and passed `nix build`**: After ~20 fixes (infinite recursion, 26.05 option/package renames, integer interpolation, env-var conflicts, etc.), the `nixosConfigurations.nixos` (desktop host) flake build succeeds for the first time. Next stage: debug laptop and server hosts one by one
- **Manual `QT_QPA_PLATFORMTHEME` conflicts with `qt.platformTheme = "gnome"`** (`modules/desktops/unified-theme.nix`): Once the NixOS `qt` module is enabled, it automatically sets `environment.variables.QT_QPA_PLATFORMTHEME` to the `platformTheme` value (`"gnome"`). Our manual `"gtk3"` produced conflicting definitions. Removed the manual line and let the qt module own it
- **`liberation-fonts` renamed** (`modules/system/fonts.nix`): In nixos-26.05 the Liberation fonts package is `liberation_ttf` (with underscore); the old `liberation-fonts` no longer exists
- **`XDG_DATA_DIRS` string vs list type mismatch + duplicate definition** (`modules/system/fonts.nix` / `modules/desktops/unified-theme.nix`): NixOS 26.05's display-manager module defines `XDG_DATA_DIRS` as a **list**, while our two modules used a **colon-separated string**. This caused (1) `either (listOf str) str` type-check failure and (2) "defined multiple times while expected to be unique" because strings don't merge. Changed both to lists so all three modules' `XDG_DATA_DIRS` concatenate automatically
- **Integer option not wrapped in `toString` inside `theme-switch` script** (`modules/desktops/unified-theme.nix`): the `writeScriptBin` script string interpolated `${startDay}` (int 6) and `${startNight}` (int 18) directly — Nix rejects `"${integer}"` with `cannot coerce an integer to a string: 6`. The trace pointed at `environment.etc.dbus-1.source` because the dbus module's `serviceDirectories` force-evaluates the whole `environment.systemPackages`, and `theme-switch` is one of them. Fix: `${toString startDay}`. **Follow-up gotcha**: when adding a comment, I wrote `# ... ${startDay} ...` inside the `''...''` string — Nix interpolates **every** `${...}` in an indented string, including comment lines, so it broke again. Final fix: escape the literal with `''${`
- **Home Manager needs its own allowUnfree config** (`flake.nix`): System-level `nixpkgs.config.allowUnfree = true` only applies to the NixOS config; HM has a separate nixpkgs instance. Added `home-manager.sharedModules = [ { nixpkgs.config.allowUnfree = true; } ]` in `mkHost` so HM also allows Steam/Discord non-free packages
- **`qt.platformTheme = "gtk3"` enum value removed** (`modules/desktops/unified-theme.nix`): nixos-26.05 only accepts `"gnome"`/`"gtk2"`/`"kde"`/`"lxqt"`/`"qt5ct"`; `"gtk3"` was dropped (Qt 6 natively supports GTK 3 integration). Changed to `"gnome"`, semantically equivalent
- **Removed redundant `services.dbus.enable = true`** in shell-dms.nix and shell-noctalia.nix: NixOS 26.05 desktop modules pull in dbus automatically, so explicit enable is redundant. Note: initially I thought this caused `cannot coerce an integer to a string: 6`, but the real cause was the integer interpolation in `theme-switch` (see above); removing the redundant explicit enable is still correct on its own
- **`environment.etc.submodule` removed `.recursive` option in 26.05**: Defaults to recursive copy for directory sources. Removed `recursive = true` in `modules/desktops/unified-theme.nix`
- **Git HM options renamed in 26.05**: `programs.git.userName`, `.userEmail`, `.extraConfig` merged into `settings.submodule`. Rewrote as `settings.user.name`, `settings.user.email`, `settings.*`
- **`programs.zsh.initExtra` → `initContent` in 26.05 (zsh only)**: Bash still uses `initExtra`. Fixed in `home/common/shell.nix`
- **Unfree packages like `steam` refused to evaluate**: Added `nixpkgs.config.allowUnfree = true` to `modules/system/default.nix` so Steam, Discord, and other non-free packages can be evaluated. Another item masked by the original infinite recursion
- **`wps-office-cn` is not a top-level package (`home/common/apps.nix`)**: Removed (NixOS official repos don't include WPS Office)
- **`nemo-extensions` is not a top-level package (`home/common/apps.nix`)**: Removed. If needed later, can be configured through the Cinnamon/Nemo module
- **`kdenlive` is not a top-level package (`home/hosts/desktop/default.nix`)**: nixos-26.05 does not expose kdenlive at the top level. Removed it (can be added via `pkgs.kdePackages.kdenlive` or explicit Qt version if needed)
- **`clangd` is not a standalone top-level package (`home/common/dev-lsp.nix`)**: `clangd` is a binary inside `clang-tools`, which is already in the list. Removed the duplicate/non-existent entry
- **Infinite recursion again in theme-hyprland.nix / theme-niri.nix due to config references**: When splitting files, the comment said "inside the config block" but the code was NOT wrapped in `config = { ... }` — the `let ... in lib.mkIf (config.xxx)` expression sat directly in the module's top-level return value, and even worse, tried to manually `lib.mkMerge` with `config.wayland.windowManager.hyprland.settings or {}`. Two lessons:
  1) **Attrset auto-merge replaces manual merge**: HM modules automatically merge attrs with the same path. hyprland.nix writes `settings = { general = {...}; decoration = {}; }`, theme-hyprland.nix writes `settings = { general = { col.* = ... }; decoration = { rounding = 12; ... }; }` — the framework recurses-merges both `general` and both `decoration` for free
  2) **Don't reference config at all**: imports order guarantees the option exists, framework handles merge. Rewrote both files as pure attrsets with zero config references
- **`pkgs.gnome.gnome-themes-extra` / `pkgs.gnome.adwaita-icon-theme` moved to top-level**: In nixos-26.05 both packages are no longer under the gnome scope; use `pkgs.gnome-themes-extra` / `pkgs.adwaita-icon-theme` directly. Affects `home/common/theme-gtk.nix`, `modules/desktops/desktop.nix`, `modules/desktops/unified-theme.nix` (3 files)
- **Non-existent `nixvim` and `nix-syntax-vim` in Neovim plugin list (`home/common/editor.nix`)**: Neither is present in nixos-26.05's `pkgs.vimPlugins`. Removed both
- **Non-existent `autopairs-nvim` in Neovim plugin list (`home/common/editor.nix`)**: nixos-26.05's `pkgs.vimPlugins` does not include `windwp/nvim-autopairs` (neovim 0.10+ has built-in pairing; can be replaced later). Removed the entry
- **Undefined variable `lspconfig` in Neovim plugin list (`home/common/editor.nix`)**: There is no package called `lspconfig` in `pkgs.vimPlugins` — the correct name is `nvim-lspconfig` (already present later in the same list). Removed the duplicate/non-existent entry
- **`networking.useDHCP` conflict with networkmanager in `modules/services/network.nix`**: In NixOS 26.05, `networking.networkmanager.enable = true` automatically sets `networking.useDHCP` to `false` (NetworkManager manages DHCP itself), so our manual `useDHCP = true` caused a conflicting-definitions error. Removed the redundant line
- **Non-existent `xdg.iconTheme` option in `home/common/theme-gtk.nix`**: Home Manager release-26.05's `xdg` module (`modules/misc/xdg.nix`) only exposes base directories (`cacheHome`/`configHome`/`dataHome`/`binHome`/`stateHome`) and session-variables-related options — **there has never been an `iconTheme`** under `xdg`. Icon themes are set exclusively through `gtk.iconTheme` (already configured to Papirus-Dark). This bogus option was copied verbatim from the old `unified-theme.nix` and had been masked by the infinite recursion that prevented option validation from running. The whole `xdg.iconTheme` block was deleted

## [v0.0.6] - 2026-11-05
### Fixed
- **`lib.mkIf` at module top level in `modules/desktops/*.nix` and `modules/input-method/default.nix` caused infinite recursion**: desktop.nix's unconditional `imports` list evaluated these module expressions. Each used `lib.mkIf config.desktop.windowManager / shell / enableInputMethod` at module top level, which forced evaluation of the `config` lazy thunk before any config values were merged → evaluating all module configs → back to the same module evaluation → CYCLE. This is exactly the pattern NixOS's error message warns about: *"you probably reference `config` in `imports`"*. Fix: move every `lib.mkIf` inside a `config = lib.mkIf ... { ... }` block so the module top level only returns a pure `{ config = ... }` attrset, and mkIf conditions are evaluated only after the module system has merged all config values. Affects `hyprland.nix`, `niri.nix`, `shell-dms.nix`, `shell-noctalia.nix`, `input-method/default.nix` (5 files)
- **Unmatched definition + theoretical recursion risk in `home/common/unified-theme.nix` when option doesn't exist**: three levels of protection, converged over two prior iterations:
  1) **Level 1 (attribute existence)**: `// optionalAttrs (config.wayland.windowManager ? hyprland)` — module top level uses `?` which only checks attrset key presence (doesn't force-evaluate the config thunk; safe from recursion). When a HM module isn't loaded, the whole option is never concatenated into the return value, eliminating unmatched definition at the source
  2) **Level 2 (value enable flag)**: inside the option value, `lib.mkIf (config.wayland.windowManager.hyprland.enable or false)` — the module is loaded but disabled yields an empty attrset
  3) **Level 3 (existing-settings fallback)**: `(...settings or {}).decoration or {}` multi-level `or {}` to safely merge with pre-existing settings
  Two earlier attempts failed: (a) original code `// optionalAttrs (config.xxx && config.xxx.enable)` evaluated `config` values at top level (theoretical recursion risk); (b) previous round moved conditions entirely inside option values but the assignment statement was still emitted when the option didn't exist (`_type = "if"` causing unmatched definition). Also changed `workspace-strip` to the string attribute name `"workspace-strip"` (hyphenated, not a valid Nix identifier)
- **Redundant `settings.xwayland` block in `home/common/niri.nix`**: Niri has built-in XWayland support and exposes no `xwayland` configuration section; the whole block was removed
- **Destructive tmpfiles rule on `/boot/loader/entries` in `modules/system/default.nix`**: `tmpfiles.rules = [ "d /boot/loader/entries - - - - 3" ]` uses an unitless age field, which systemd interprets as **seconds** — so every boot wipes out every boot entry that NixOS just wrote, leaving an empty boot menu or no boot at all. The tmpfiles rule was deleted; `boot.loader.systemd-boot.configurationLimit = 3` is enough to keep the last three generations
- **`wayland.windowManager.hyprland.keybinds` / `binds` do not exist**: the Home Manager hyprland module has no `keybinds` or `binds` option (`The option 'home-manager.users.<user>.wayland.windowManager.hyprland.binds' does not exist`). Keyboard and mouse bindings now use the `settings.bind` / `settings.bindm` lists (native Hyprland `bind` / `bindm` directives, same keys and actions); `settings.xwayland.enable` was removed (XWayland is controlled by the system-level `programs.hyprland.xwayland.enable`), and the redundant `rule = ` prefix was dropped from `windowrulev2` entries
- **`programs.zsh.prompt` does not exist**: the Home Manager zsh module has no `prompt` option (`The option 'home-manager.users.<user>.programs.zsh.prompt' does not exist`). The line was removed; the prompt is handled solely by `programs.starship.enable` with `enableZshIntegration`
- **Invalid alias key names in `home/common/shell.nix`**: `cd..`, `..`, `...` are not valid Nix identifiers (`.` is not an identifier character, `...` is the function parameter ellipsis token); changed to string attribute names `"cd.."` / `".."` / `"..."`
- **Verified `qt6Packages` attribute names against nixos-26.05 sources**: checked every `qt6Packages.*` reference in the codebase against `qt6-packages.nix` and the qt6 core scope. `adwaita-qt` exists only as a top-level attribute (`pkgs/by-name/ad/adwaita-qt`), not inside `qt6Packages`; removed `qt6Packages.adwaita-qt` from `modules/desktops/desktop.nix` while keeping the correct top-level `adwaita-qt`. `qt6Packages.fcitx5-qt`, `qt6Packages.fcitx5-chinese-addons`, `qt6Packages.fcitx5-configtool` all exist in the scope and were left unchanged
- **`home/common/unified-theme.nix` module's return-value top-level expression referenced `config`, causing infinite recursion (final root-cause fix)**:
  - Previously used a two-layer guard (`? hyprland` which only checks attrset key presence without forcing config value evaluation, plus `lib.mkIf` inside the option value), and assumed this was safe — **still triggered recursion in practice**
  - **Root cause re-located**: the NixOS modules framework builds the config thunk by first collecting **every module's return-value expression** (the attrset literal), then merging them. `unified-theme.nix` returned `{ gtk = ... } // optionalAttrs (config.wayland.windowManager ? hyprland) { settings = ... }`. The framework evaluates `//` → `optionalAttrs` needs to evaluate `config.wayland.windowManager ? hyprland` → the config thunk isn't built yet (the framework is *in the process of collecting return values!*) → **CYCLE**
  - **Key insight**: **any reference to `config` inside a module function's top-level return-value expression (not inside `config = { ... }` block) — even the seemingly lazy `? xxx` attrset key check — can trigger recursion**
  - **Final fix: split files + host-level imports decide**:
    1. `home/common/theme-gtk.nix` (pure GTK/XDG, no config reference, unconditionally imported)
    2. `home/common/theme-hyprland.nix` (Hyprland colors, `lib.mkIf` inside the config block, explicitly imported by desktop.nix — where hyprland HM module is already in imports so the option always exists)
    3. `home/common/theme-niri.nix` (Niri colors, same pattern, imported by laptop.nix)
    4. Deleted `home/common/unified-theme.nix`
    5. Updated `install.sh` / `install_en.sh` to output the new file paths

## [v0.0.6] - 2026-11-04
### Fixed
- **flake.nix top-level `let` plus flake evaluator rejecting top-level `let`**: Two consecutive failed attempts. First, a `let ... in { ... }` was placed *inside* the attrset between properties — Nix reported `syntax error, unexpected 'let', expecting 'inherit'`. Second, moving `let ... in` to the outermost level still got rejected by the flake evaluator, which requires the flake.nix **top-level expression to be a plain attrset**. Final fix: top-level is now plain `{ ... }`, `nixConfig` inlines substituters / trusted-public-keys directly, and the two arrays are re-declared in the `outputs` inner `let` for `specialArgs` consumption. A file-top comment documents this flake evaluator constraint
- **Wrong Nix option path**: The SDDM config in `modules/desktops/unified-theme.nix` used `services.sddm` (does not exist in NixOS 26.05). Changed to `services.displayManager.sddm`, and fixed `config.services.sddm.enable` → `config.services.displayManager.sddm.enable`. This mistake would make Nix evaluation fail immediately
- **Missing `nixosConfigurations.<host>`**: `flake ... does not provide attribute 'nixosConfigurations.my-hostname'` is caused by the empty `nixosConfigurations` set in flake.nix — host entries are only written by `install.sh` when it runs from the repository root, and `my-hostname` is merely a documentation placeholder. `install.sh` / `install_en.sh` now self-locate: they `cd` into the repository root based on the script's own path (`BASH_SOURCE`), so the host config is written correctly no matter which directory the script is launched from; an incomplete layout (missing `flake.nix` / `hosts` / `home`) aborts with a clear error
- **Install failure where flakes are not enabled**: `experimental Nix feature 'nix-command' is disabled` was raised. Every nix invocation in `install.sh` / `install_en.sh` / `update.sh` / `update_en.sh` now goes through `NIX=(nix --extra-experimental-features "nix-command flakes")`, so it no longer depends on the target system's `nix.conf`; the `setup-disk.sh` / `setup-disk_en.sh` install instructions now include `sudo NIX_CONFIG='experimental-features = nix-command flakes' nixos-install --flake .#<host>`, and the FAQ documents all three workarounds
- **`lib.mkIf` wrapping a bare path inside `imports`**: `trying to define a value of type 'path' rather than an attribute set for the option ''` was raised. `(lib.mkIf cond ./x.nix)` in an `imports` list hands a raw path to the module system as a definition, which it cannot handle. Now written as `imports = [ ... ] ++ lib.optional cond ./x.nix` (`imports` accepts plain paths and list concatenation, but not nested lists)
- **Warning from `auto-optimise-store` in the flake `nixConfig`**: this is a restricted setting, so clients ignore it and print `ignoring the client-specified setting 'auto-optimise-store'`. It was removed from `nixConfig` and is now set solely through the system-level `nix.settings` in `modules/system/default.nix`
- **`undefined variable 'config'`**: `modules/desktops/unified-theme.nix` and `home/common/unified-theme.nix` referenced `config` while only declaring `{ pkgs, lib, ... }` as arguments; `config` is now bound. The unused top-level `let` block in the NixOS theme module (`getThemeMode` script and `lib.mkDefault` bindings) was removed as well
- **Non-existent SDDM options and outdated package names**: options such as `services.displayManager.sddm.greeterEnvironment` do not exist. In 26.05 `services.displayManager.sddm` only exposes 11 options (`enable`, `package`, `theme`, `settings`, `wayland`, `autoLogin`, ...), so neither `displayServer` nor `greeterEnvironment` is valid: `sddm.nix` drops `displayServer` (Wayland is selected via `wayland.enable`) and `unified-theme.nix` drops the whole greeter environment block. Package names were corrected too: `libappindicator-gtk3` (removed from nixpkgs) → `libayatana-appindicator`, `networkmanager-applet` → `networkmanagerapplet` (DMS and Noctalia modules)
- **`imports` placed inside `config` broke evaluation**: `The option 'imports' does not exist` was raised, defined in `modules/desktops/desktop.nix`. `imports` is a module-level attribute, not an option, so it cannot live inside a `config` block. It is now hoisted to the top level, and conditional logic no longer lives in `imports` (see the next entry); the conditional polkit agent packages in `environment.systemPackages` were also switched from `lib.mkIf` to `lib.optional` (a list element must be a package, not an attrset produced by `mkIf`)
- **`i18n.locales` option removed**: `The option 'i18n.locales' does not exist` was raised. The option was removed in NixOS 24.11; `modules/system/default.nix` now uses `i18n.extraLocales = [ "zh_CN.UTF-8" "en_US.UTF-8" ]` (plain locale names, without the ` UTF-8` charset suffix)
- **`boot.efi` option does not exist, breaking evaluation**: `The option 'boot.efi' does not exist` was raised. `modules/boot/default.nix` wrongly used `boot.efi` (no such option in NixOS) and `boot.loader.systemd-boot.efiSysMountPoint` (the option actually lives under `boot.loader.efi`). Now uses `boot.loader.efi.canTouchEfiVariables` and `boot.loader.efi.efiSysMountPoint = "/boot"`, and the invalid `boot.efi.enable` is removed
- **New host config not tracked by Git**: `Path 'hosts/<host>/configuration.nix' in the repository ... is not tracked by Git` — Nix only reads tracked files for flakes inside a git repository. `install.sh` / `install_en.sh` gained a `git_track()` helper that stages the generated host config, `flake.lock` and hardware configuration, plus a safety-net call before `nix flake check`; README option 3 and the FAQ now include the manual `git add` step
- **Unified disk layout on LVM**:
  - `setup-disk.sh` / `setup-disk_en.sh` create only an EFI and a data partition (the data partition is a LUKS2 container when encryption is enabled); `/` and `/home` are no longer separate partitions, `/` and swap are LVM logical volumes and `/home` lives under `/`
  - Swap LV size now scales with disk capacity (10% of the disk, clamped to 2–16 GiB) instead of a fixed 16 GiB
  - Added logical volume existence checks and `-y` on `pvcreate`/`lvcreate` so the script can be re-run safely

### Added
- **Installation guide website**: New `hl4w-install/` directory with two standalone bilingual HTML pages (`index.html` / `index_en.html`). Technical-installation-guide style with sticky sidebar TOC, three-option tabs, step cards, flag tables, collapsible FAQ, scroll-spy highlight and mobile-responsive layout

### Changed
- **oh-my-rime now defaults to the CNB mirror**: `inputs.oh-my-rime` switched its default source from `github:Mintimate/oh-my-rime/main` to `git+https://cnb.cool/Mintimate/rime/oh-my-rime` (verified reachable, same `main` default branch), with the GitHub upstream URL kept as a commented alternative for switching back; run `nix flake update oh-my-rime` after changing the source to refresh the lock entry. README, architecture and FAQ updated accordingly
- **flake.nix full audit and comment enhancement**: Fully audited against the NixOS 26.05 and Home Manager release-26.05 official specs (fetched HM's flake.nix source to confirm the `nixosModules.home-manager` path); verified all inputs align (`nixos-26.05` + `release-26.05`), the oh-my-rime source-input chain is complete (flake inputs → extraSpecialArgs → home/common/input.nix), and the cache-config variables in specialArgs are actually consumed by modules/system/default.nix; added comments for the USERNAME placeholder format constraint, the double inputs injection via extraSpecialArgs / specialArgs, and the empty nixosConfigurations default
- **Removed GitHub Actions CI**: Deleted `.github/workflows/build.yml` (remote CI is not needed at this stage); synced — removed the "Continuous Integration" section from `architecture.md` / `architecture_en.md`, and dropped the CI mentions from the README directory tree and documentation index

### Documentation
- **FAQ rewritten**: Added practical new questions — regenerating flake.lock, adding custom fonts, switching Catppuccin flavor, DMS Shell / Noctalia Shell configuration — and consolidated the previously scattered single-tool sections (dust, duf, tokei, hyperfine, procs) into one quick-reference table. Added non-interactive install.sh flag documentation; the desktop-shell section now points to the `desktop.shell` option and the actual NixOS module names; the wallpaper-colors-not-applying section gained a full troubleshooting checklist; troubleshooting expanded with more NixOS 26.05-specific issues (kdePackages/qt6Packages prefixes, etc.)
- **Shortcuts docs aligned with actual config**: Hyprland shortcut table now uses physical key names (`Super + F11` instead of Hyprland's internal `FULL` alias); floating rules document matched by `class`; each WM section gained a config summary (master layout, gaps, animations, XWayland); mouse bindings explain side-button passthrough to apps; Niri notes the top workspace strip; the whole file now states that it mirrors the Nix configuration and reminds users to run `home-manager switch` after edits
- **Reconciled the three install paths and script call chain**: README option 1 removed the redundant pre-clone step (`setup-disk.sh` clones into `/mnt/etc/nixos` and invokes `install.sh` itself), replaced with "download `setup-disk.sh` from the ISO → run it → cd to `/mnt/etc/nixos` and run `nixos-install`"; option 2 now lists every follow-up step explicitly (`nix flake update` on the first run, auto-generated `flake.lock`/hardware config, `nixos-rebuild switch --flake .#<hostname>`, optional `home-manager switch`); the closing banner of `setup-disk.sh`/`setup-disk_en.sh` now prints the repository location `/mnt/etc/nixos` explicitly so users do not run `nixos-install` from the wrong directory
- **Docs synced with the disk layout and call chain**: `glossary.md` logical-volume entry updated to `root`/`swap` with a note that `/home` lives under `/`; `migration.md` hardware-config check items now read "root LV `/dev/vg/root` / swap LV `/dev/vg/swap` / EFI boot partition"; `architecture.md` and `faq.md` initial-install examples describe the full chain: setup-disk.sh clones into `/mnt/etc/nixos` then calls install.sh to finish host config and hardware generation, so the ISO flow no longer requires a pre-cloned repo

## [v0.0.6] - 2026-11-02
### Fixed
- **Script robustness (all 14 scripts under `scripts/`)**:
  - `setup-disk.sh` / `setup-disk_en.sh` rewritten: fixed overlapping p3/p2 on the unencrypted path, `mkswap` running before the root filesystem was mounted, wrong partition naming for `/dev/sda` (now derived by `part_name()`), duplicated `mkfs`; added passphrase confirmation to the encrypted flow; replaced `eval` with array arguments
  - `setup-disk.sh` / `setup-disk_en.sh` added interactive selection: when `-T/-W/-S` are omitted, an interactive terminal prompts for host type / window manager / desktop shell (Enter keeps the default); `-y` or non-TTY stdin falls back to `desktop`/`hyprland`/`dms`; explicitly passed values are validated and invalid ones fail fast
  - `clean.sh` / `clean_en.sh`: fixed `-s`/`-g` clearing each other (which cleaned nothing); `nix store gc` now runs via `sudo` (the store is root-owned)
  - `update.sh` / `update_en.sh`: hostname now falls back to a detection chain; `-H` without an argument errors out; builds use the full attribute path `nixosConfigurations.<host>.config.system.build.toplevel`
  - `setup-direnv.sh` / `setup-direnv_en.sh`: install via `nix profile install nixpkgs#direnv` (`nix-env -iA nixos.*` is unavailable in flake setups); skip `direnv allow` when `.envrc` is absent; create directory and file before appending the hook
  - `wallpaper-color.sh` / `wallpaper-color_en.sh`: `find` arguments are now built as an array (the previous string concatenation made globs never match); fixed `local name=$(...)` declarations; `wal -R` failures no longer abort; hyprpaper applies the wallpaper to all monitors and the unverified `noctalia-shell`/`dms-shell` CLI flags were removed; `-h` no longer requires pywal
  - `wallpaper-watcher.sh` / `wallpaper-watcher_en.sh`: initialized `LAST_CACHE_MODIFIED` (previously uninitialized and broke numeric comparison); read the wallpaper path directly from `~/.cache/wal/wal`; a failed color extraction no longer kills the watcher; polling interval configurable via `WATCH_INTERVAL`
  - `install.sh` / `install_en.sh`: `youruser` placeholder replacement now escapes sed metacharacters and verifies the result; `POWER_MANAGEMENT` explicitly initialized; non-interactive mode (`-y`) fails fast on missing arguments instead of blocking on prompts; added validation for host type, window manager, desktop shell and polkit agent; `nixos-generate-config` automatically adds `--root /mnt` inside the installer; removed the Intel `i915.enable_psr=0` kernel parameter; build hints use the full attribute path
- **Fixed NixOS vs Home Manager module boundary confusion (critical)**:
  - `wayland.windowManager.hyprland` / `wayland.windowManager.niri` are Home Manager modules, not available in NixOS system config → Refactor: NixOS layer uses `programs.hyprland`/`programs.niri` for installation; detailed config moved to `home/common/hyprland.nix`/`niri.nix`
  - `gtk.*` / `xdg.iconTheme` are Home Manager options → moved from `modules/desktops/unified-theme.nix` to `home/common/unified-theme.nix`; system layer keeps only `qt`/`services.displayManager.sddm`/`environment.*`
  - NixOS `qt` module only supports `enable`/`platformTheme`/`style`; removed non-existent `qt.iconTheme`/`qt.font`
- **Removed non-existent NixOS options (critical)**:
  - Deleted `security.pam.enableSSS = false`
  - Deleted `security.faillock.enable = true`
  - Deleted `programs.noctalia-shell.enable` / `programs.dms-shell.enable` (packages, not module options)
- **Fixed Nix syntax errors (critical)**:
  - `services.display-manager` → `services.displayManager` (hyphen is not a valid Nix identifier; parsed as subtraction)
  - `services.sddm` → `services.displayManager.sddm` (`services.sddm` does not exist in NixOS and would fail evaluation)
- **Hyprland 0.55 (NixOS 26.05) compatibility**:
  - Removed `hyprnix` flake input, using native NixOS module
  - Added `configType = "hyprlang"` (0.55+ defaults to Lua)
  - `misc.xwayland = true` → `xwayland.enable = true`
  - Removed deprecated `hyprland-plugins.*` and standalone `xwayland` package
  - `kb_layout = "us,cn"` → `"us"` ("cn" is not a valid XKB layout; Chinese handled by fcitx5)
- **Home Manager 26.05 compatibility**:
  - Added `home.stateVersion = "26.05"` (HM 26.05 has no default; must be set explicitly)
  - `gtk.gtk4.theme` no longer mirrors `gtk.theme` by default; explicitly set `Adwaita-dark`
  - Fixed `gtk.theme.package`: `adwaita-icon-theme` (icon package) → `gnome-themes-extra` (Adwaita theme package)
- **Fixed deprecated/removed package names**:
  - `noto-fonts-cjk` → `noto-fonts-cjk-sans` + `noto-fonts-cjk-serif`
  - Removed non-existent `noto-fonts-emoji` (kept `noto-fonts-color-emoji`)
- **Fixed Home Manager option location error**:
  - `programs.yazi.shell.enableZoxideIntegration` → `programs.yazi.settings.shell.enableZoxideIntegration` (HM yazi module has no top-level shell option)
- **Fixed install.sh generated Home Manager config**:
  - Added imports for `unified-theme.nix` and the selected WM module (`hyprland.nix`/`niri.nix`)
- **Fcitx5 vs oh-my-rime conflict fix**:
  - Removed system-level `rime-data-*` packages
- **wallpaper-watcher.nix invalid options**:
  - Removed `systemd.user.enable = true`
- **Cleanup invalid config**:
  - Removed `allowedUDPPorts = [ 80 443 ]` (HTTP/HTTPS are TCP only)
  - Removed standalone `nvidia-settings` (included in driver)
- **Fixed font package reference causing build failure**:
  - `fonts.nix` `XDG_DATA_DIRS` still referenced the split-away `pkgs.noto-fonts-cjk` → now `noto-fonts-cjk-sans` + `noto-fonts-cjk-serif`
- **Fixed CI and build scripts**:
  - `.github/workflows/build.yml` watched branch `main` → `master` (matching the actual branch, otherwise CI never triggers)
  - `.github/workflows/build.yml` build targets `nix build .#desktop`/`.#laptop`/`.#server` (non-existent flake outputs) → evaluate with `nix flake check --no-build`, then discover `nixosConfigurations` dynamically and build the full attribute path `nixosConfigurations.<host>.config.system.build.toplevel`; if no host is declared, emit a warning and skip building
  - `.github/workflows/build.yml` rewritten as a single-job pipeline: added `concurrency` to cancel superseded runs on the same branch, passed the host list via `env` instead of interpolating it into the shell, and kept evaluation as the gate before building
  - `.github/workflows/build.yml` dropped the standalone `nix flake lock` step (committing `flake.lock` to the repo is recommended to pin dependencies) and enabled the `auto-allocate-uids` experimental feature
  - `Makefile` `switch-home` hardcoded placeholder `youruser@desktop` → now `USER`/`HOST` variables, supporting `make USER=<name> HOST=<host>`
  - `Makefile` `build` target `nix build .#$(HOST)` (non-existent flake output) → `nix build .#nixosConfigurations.$(HOST).config.system.build.toplevel`
- **Removed duplicated theme environment variables at system level**:
  - Removed `GTK_THEME`/`GTK2_RC_FILES`/`QT_STYLE_OVERRIDE`/`XDG_ICON_THEME` (higher priority than Home Manager user-level config; would override `gtk`/`xdg.iconTheme` modules)
- **Fixed desktop shell modules**:
  - `shell-dms.nix` now uses the official NixOS 26.05 `programs.dms-shell` module (brings dependencies and `dms.service` systemd startup) instead of installing the raw `dms-shell` package
  - `shell-noctalia.nix` removed `blueberry` (no longer in 26.05); `services.power-management.enable` (non-existent) → `powerManagement.enable`; added `services.upower.enable`; trimmed runtime deps already wrapped by the `noctalia-shell` package

### Changed
- **Clarified shell naming status**: In nixos-26.05 neither `dms-shell` nor `noctalia-shell` was renamed; upstream `dux-shell` (DMS 2.0) and `noctalia` v5 are new packages not backported to the 26.05 stable branch, so existing names are kept
- **Architecture refactor**: WM detailed config moved from NixOS system layer to Home Manager user layer, conforming to NixOS native module boundaries
- **Flake simplification**: Removed `hyprnix` flake input
- **Unified user group declarations**: `video`/`audio`/`docker` groups in `hosts/common/default.nix`
- **Unified terminal floating rules**: Added `foot` terminal floating rule to Hyprland windowrulev2
- **Updated architecture docs**: `architecture.md` and `architecture_en.md` synced with module boundary refactor

### Documentation
- **Added terminology glossary**: `docs/glossary.md` and `docs/glossary_en.md` define canonical terms, code identifiers and style rules
- **Unified documentation terminology**: README, architecture, FAQ, migration and shortcuts documents now use `DMS Shell` / `Noctalia Shell`, `Home Manager`, `generation`, `flake configuration name` consistently; `CHANGELOG` keeps historical wording untouched
- **Synced documentation content**: architecture inputs updated (oh-my-rime replaces hyprnix), font packages corrected (`noto-fonts-cjk-sans`/`serif`), glossary entries added to the docs index and `pkgs.lix` usage fixed; FAQ and migration guide now cover the `setup-disk.sh` install path, the `nix flake update` prerequisite, the full `nixosConfigurations` build attribute path and `clean.sh` flags; wallpaper commands unified as `wp-color -s/-d/-a/-l/-c` (removed non-existent `wp-apply`/`wp-list`, fixed the argument-less `wp-color -s` usage); SDDM option path corrected to `services.displayManager.sddm`; `powerManagement.cpuFreqGovernor` no longer prefixed with `services`; shortcuts docs point to `home/common/` for Hyprland/Niri configuration and now cover floating rules (including Foot) and keyboard layout
- **Generic documentation examples**: `setup-disk.sh` examples in README, architecture and FAQ now use `<disk>`/`<hostname>`/`<username>` placeholders and explain the interactive `-T/-W/-S` prompt and the `-c` no-encryption flag
- **README restructured**: features grouped into "Desktop & Appearance / Installation & System / Chinese & Office / Terminal & Development", new "Pre-deployment verification" and "Daily Operations" sections, unified terminology and full attribute-path guidance with duplicated paragraphs removed; the Chinese and English versions now share the same layout
- **Documented interactive selection and CI**: README and architecture describe the interactive `-T/-W/-S` prompts of `setup-disk.sh` and the `-y`/non-TTY fallbacks; architecture gained a "Continuous Integration" section covering `nix flake check --no-build`, dynamic host discovery and the full build attribute path, plus a recommendation to commit `flake.lock`

## [v0.0.5] - 2026-06-16
### Added
- **GPL v3.0 License Update**: Verified and confirmed the project uses the complete GNU General Public License v3.0
- **Documentation Version Unification**: Updated all documentation files to version v0.0.5
  - `flake.nix` - Flake entry file version update
  - `docs/architecture.md` - Architecture documentation version update
  - `docs/architecture_en.md` - Architecture documentation (English) version update
- **Author Information**: Added author information "Author: Silas Zhang (2026)" to README documentation and all script files
- **Bash Shell Support**: Added complete Bash configuration support
  - System-level Bash installation and enablement (`modules/system/default.nix`)
  - User-level Bash configuration (`home/common/shell.nix`)
  - Starship prompt integration with Bash
  - Bash and Zsh share the same environment variables and alias configuration
- **Repository Name Update**: Changed repository name from `nixfiles26` to `nixfiles`
- **Repository URL Update**: Added dual repository URLs for Gitee and GitHub
  - Chinese users: `https://gitee.com/hl4w/nixfiles.git`
  - International users: `https://github.com/hl4w/nixfiles.git`
- **Keyboard Shortcuts Documentation**: Created Hyprland/Niri keyboard shortcuts reference documentation
  - `docs/shortcuts.md` - Chinese shortcuts documentation
  - `docs/shortcuts_en.md` - English shortcuts documentation
- **Firefox Shortcut**: Added `Super+B` to open Firefox browser
- **Unified Application Shortcuts**: Unified application shortcuts configuration between Hyprland and Niri
  - `Super+R` - Application launcher (Rofi)
  - `Super+Return` - Terminal (Foot)
  - `Super+E` - File manager (Nemo)
  - `Super+B` - Firefox browser
  - `Super+Q` - Close window
  - `Super+C` - VSCodium
  - `Super+P` - Power menu (Rofi)
  - `Super+Shift+Q` - Quit window manager
- **VSCodium Support**: Added VSCodium (open-source VS Code) as the default editor
  - User-level `vscodium` package installation (`home/common/apps.nix`)
  - Shortcut `Super+C` to open VSCodium
- **Script Shebang Update**: Updated all sh script shebangs from `#!/bin/sh` to `#!/usr/bin/env bash` to ensure proper bash syntax execution
### Changed
- **License Verification**: Confirmed LICENSE file content complies with GNU GPL v3.0 standard text
- **Image viewer replacement**: Replaced `eog` (Eye of GNOME, GTK3) with `loupe` (official GNOME successor, GTK4/LibAdwaita, Wayland-native) in `home/common/apps.nix`; visually consistent with evince/nemo and supports HEIF/AVIF/JPEG XL. Architecture, FAQ, and migration docs (both languages) updated accordingly
- **NetworkManager tooling optimization (NixOS 26.05)**:
  - Moved VPN plugins from `home/hosts/laptop/default.nix` (user-level `home.packages`) to `hosts/laptop/configuration.nix` via `networking.networkmanager.plugins`, since the NM daemon runs as root and can only load system-level plugins
  - Added `networkmanager-openvpn` (most common VPN protocol)
  - Enabled `networking.networkmanager.wifi.powersave = true` (laptop WiFi power saving, officially recommended by NixOS)
  - Confirmed `nmcli`/`nmtui` are auto-installed with `networking.networkmanager.enable = true`, no separate declaration needed
- **oh-my-rime input method config framework refactor**: Changed oh-my-rime from `home.packages` (not a nixpkgs package, causes evaluation error) to a flake input (`github:Mintimate/oh-my-rime/main`); deploys schema/dict/lua files via symlinks to `~/.local/share/fcitx5/rime/` using `home.file`; uses `default.custom.yaml` to override `schema_list` and lets RIME auto-generate the writable `installation.yaml`
- **Added Fcitx5 Catppuccin theme**: Added `catppuccin-fcitx5` to `fcitx5.addons` in `modules/input-method/default.nix`, configured `Theme=catppuccin-mocha-mauve` via `~/.config/fcitx5/conf/classicui.conf` through `home.file`; supports 4 flavors (latte/frappe/macchiato/mocha) × 14 accent colors
### Fixed
- **Fixed FLAKE_NAME not quoted causing nix syntax error in install.sh**: `scripts/install.sh` and `scripts/install_en.sh` inserted host entries into the `nixosConfigurations` block of `flake.nix` with unquoted attribute names (e.g. `my-desktop-config = mkHost "my-desktop";`). Nix parses unquoted attribute names containing hyphens as subtraction (`my - desktop - config`), causing `nix flake check` and `nixos-rebuild` to fail. Now generates `"${FLAKE_NAME}" = mkHost "${HOSTNAME}";` instead
- **Fixed fragile sed substitution in install.sh**:
  - Added `sed_escape_replacement()` helper to escape `\`, `&`, `/` in replacement strings, preventing sed breakage when username/email/hostname contain metacharacters
  - sed substitutions for Git username, email, and flake.nix username now use precise field-level patterns (e.g. `userName = "Your Name"`) with placeholder existence checks for idempotent runs: repeated execution no longer silently does nothing but emits a `warn` notice
  - Moved `sed_escape_replacement()` definition to the helper functions area, preventing it from being defined after its first use
- **Fixed flake.nix host entry insertion logic in install.sh**:
  - Replaced the `a \\...\\\n` sed append command (complex escaping, inconsistent across sed versions) with `awk index()` matching the `nixosConfigurations = {` line for precise insertion
  - Switched `grep` detection to `grep -qF` fixed-string matching, eliminating the 4-space vs 6-space indentation mismatch
  - Added post-insertion verification: fails fast with `error` instead of silently continuing on insertion failure
- **Fixed NetworkManager DNS option path in network.nix**: `services.networkmanager.dns` does not exist in NixOS; the correct path is `networking.networkmanager.dns`, meaning the DNS management setting was not taking effect. Corrected to `networking.networkmanager.dns = "systemd-resolved"`
- **Fixed oh-my-rime fetch and configuration errors in input.nix**:
  - `home.packages = [ oh-my-rime ]`: oh-my-rime is not a nixpkgs package, causing Nix evaluation error
  - `fetchFromGitHub { owner = "lotem"; rev = "master"; sha256 = fakeSha256 }`: actual repo is `Mintimate/oh-my-rime` with default branch `main`, and `fakeSha256` is a dev placeholder that fails to build
  - `schema_list` in `installation.yaml` referenced `luna_pinyin_simp`, `flypy`, `bopomofo` which do not exist in oh-my-rime (actual schemes: `rime_mint`, `rime_mint_flypy`, etc.)
  - `__patch` referenced `default.custom.yaml`, `luna_pinyin.custom.yaml`, `key_bindings.custom.yaml` etc. which do not exist in the oh-my-rime repo
  - Config files were written to `~/.config/rime/` via `xdg.configFile."rime/..."`, but fcitx5-rime's actual data directory is `~/.local/share/fcitx5/rime/`
## [v0.0.4] - 2026-06-15

### Added

- **Script Standardization**: Unified structure and style across all shell scripts
  - Added consistent color variables (RED, GREEN, YELLOW, NC)
  - Standardized logging functions (`info()`, `warn()`, `error()`)
  - Added `confirm()` function with non-interactive mode support
  - Added `usage()` function for displaying help information
  - Added HL4W branding to all scripts
- **update.sh Enhancement**: Added hostname parameter support for specifying target host for build
- **setup-direnv.sh Enhancement**: Added automatic Shell type detection, supporting bash/zsh/fish
- **Script Synchronization**: Ensured all Chinese and English script versions have identical functionality

### Changed

- **install.sh/install_en.sh Synchronization**: Updated English version to match all improvements from Chinese version (host backup, flake validation, update command documentation)
- **clean.sh/clean_en.sh Optimization**: Updated confirm function with non-interactive mode support

## [v0.0.3] - 2026-06-15

### Added

- **Enhanced CLI Toolset**: Added more modern command-line tools
  - `yazi` - Fast terminal file manager (written in Rust)
  - `dust` - Disk usage analysis tool
  - `duf` - Disk space viewer
  - `tokei` - Code statistics tool
  - `hyperfine` - Command performance testing tool
  - `procs` - Enhanced ps command
  - `zoxide` - Smart directory navigation tool
- **Yazi Configuration Integration**: Configured Yazi file manager in `home/common/cli.nix` with zoxide integration
- **Zoxide Navigation**: Enabled Zoxide smart directory jumping in `home/common/cli.nix`
- **Wallpaper Repository**: Added full wallpaper collection download URL `https://github.com/hl4w/wallpaper.git` to `wallpapers/README.md`
- **Project Version Update**: Updated version number to v0.0.3 across all documentation files

### Changed

- **CLI Tools Modularization**: Separated CLI tools from `apps.nix` into a dedicated `home/common/cli.nix` module for clearer structure
- **shell.nix Streamlined**: Removed duplicate configurations with CLI module to maintain separation of concerns
- **Documentation Updates**: Updated README, architecture docs, FAQ, and migration guide to reflect the latest project status
- **Wallpaper README Updated**: Updated file list in `wallpapers/README.md` to only include actual existing `default.jpg`

### Fixed

- **Fixed Lix Configuration**: Corrected Lix reference in `modules/system/default.nix`, using `pkgs.lix` instead of `pkgs.lixPackageSets.stable.lix`
- **Fixed Directory Structure Documentation**: Updated directory tree in architecture documentation to match actual file structure
- **Fixed Wallpaper README**: Corrected default wallpaper filename from `default.png` to `default.jpg`

## [v0.0.2] - 2026-06-14

### Added

- **GPU Auto-Detection**: Added lspci hardware detection in install.sh
  - NVIDIA GPU: Automatically adds `modules/hardware/nvidia.nix` import and kernel parameters
  - AMD/ATI GPU: Automatically adds `amdgpu.si_support=1` and `amdgpu.cik_support=1` kernel parameters
  - Intel integrated GPU: Automatically adds `i915.enable_psr=0` kernel parameter
  - Unknown GPU uses generic configuration
- **English Version Support**: Created English versions for all scripts
  - `scripts/install_en.sh` - Installation script (English)
  - `scripts/wallpaper-watcher_en.sh` - Wallpaper watcher script (English)
  - `scripts/wallpaper-color_en.sh` - Wallpaper color script (English)
  - `scripts/setup-disk_en.sh` - Disk setup script (English)
  - `scripts/clean_en.sh` - Cleanup script (English)
  - `scripts/update_en.sh` - Update script (English)
  - `scripts/setup-direnv_en.sh` - direnv setup script (English)
- **English Documentation**: Created English versions of project documentation
  - `README_en.md` - Project README (English)
  - `docs/CHANGELOG_EN.md` - Changelog (English)
  - `docs/architecture_en.md` - Architecture documentation (English)
  - `docs/faq_en.md` - FAQ documentation (English)
  - `docs/migration_en.md` - Migration guide (English)
- **Development Language LSP Support**: Added complete language support for Go, Python, Rust, and C/C++ (user-level configuration)
  - **C/C++**: clangd, clang-tools, cmake, ninja, gdb, lldb
  - **Go**: go, gopls
  - **Python**: python3, pyright
  - **Rust**: rustc, rust-analyzer, rustfmt, cargo
- **Neovim LSP Configuration**: Configured LSP servers for all supported languages (nil_ls, clangd, gopls, pyright, rust_analyzer)

### Changed

- **NixOS 24.11+ Graphics Configuration**: Replaced `hardware.opengl` with `hardware.graphics`
  - `hardware-common.nix` uses `hardware.graphics.enable = true`
  - install.sh generates GPU generic configuration during installation
  - Simplified OpenGL configuration (`driSupport` and similar options are now auto-enabled)
- **Audio Configuration Modularization**: Consolidated audio config to `modules/hardware/sound.nix`
  - Contains rtkit (real-time audio service), PipeWire (modern audio server), PulseAudio compatibility
  - `hardware-common.nix` simplified, only contains reference comment
- **Desktop Configuration Optimization**: Refactored `desktop-common.nix`, separated defaults from host-specific config
  - `modules/desktops/desktop.nix` provides desktop option defaults
  - `hosts/common/desktop-common.nix` only contains generic config (user groups, etc.)
  - install.sh generates host-level config based on user selection
- **Documentation Structure Optimization**: Moved changelog to `docs/` directory
  - `CHANGELOG.md` → `docs/CHANGELOG.md`
  - `CHANGELOG_EN.md` → `docs/CHANGELOG_EN.md`
- **Unified Documentation Naming Convention**: Changed English document naming from `.en.md` to `_en.md`
  - `README.en.md` → `README_en.md`
  - `docs/architecture.en.md` → `docs/architecture_en.md`
  - `docs/faq.en.md` → `docs/faq_en.md`
  - `docs/migration.en.md` → `docs/migration_en.md`
- **Updated README**: Fixed documentation links from `.zh.md` to `.md`
- **Updated Architecture Documentation**: Enhanced directory structure tree with all actual files:
  - `modules/boot/plymouth.nix` - Plymouth boot animation configuration
  - `modules/hardware/firmware.nix` - Additional firmware support
  - `modules/hardware/nvidia.nix` - NVIDIA graphics driver configuration
  - `modules/hardware/sound.nix` - Audio system configuration
  - `home/common/wallpaper-watcher.nix` - Wallpaper watcher user service
  - `secrets/example.age` and `secrets/README.md`
  - All wallpaper files in `wallpapers/` directory
- **Updated Project Version**: Updated `flake.nix`, `README.md`, `README_en.md` to v0.0.2
- **NixOS 26.05 Compatibility**: Updated `breeze-icons` package reference from `pkgs.breeze-icons` to `pkgs.kdePackages.breeze-icons` for better KDE package version compatibility
- **Modern System Tools**: Replaced `htop` with `btop` (modern system monitoring) and added `fastfetch` (fast system info display) at user level
- **Extended Font Support**: Added `noto-fonts-color-emoji`, `fira-code`, `source-code-pro`, `iosevka`, `font-awesome` font packages
- **Added Spell Checker**: System-level installation of `nuspell` engine (3x faster than Hunspell) with English dictionaries (`hunspellDicts.en-us`, `hunspellDicts.en-gb-ise`). Note: Nuspell/Hunspell does not support Chinese spell checking
- **Optimized Boot Configuration**:
  - Removed explicit `boot.initrd.systemd.enable` (enabled by default in NixOS 26.05)
  - Added quiet boot kernel parameters: `quiet`, `splash`, `rd.udev.log_level=3`, `rd.systemd.show_status=auto`
  - Set `boot.consoleLogLevel = 3` and `boot.initrd.verbose = false` to reduce boot logging
  - Consolidated `loader.efi` and `loader.systemd-boot` configurations
  - Explicitly disabled other bootloaders (grub, generic-extlinux-compatible)
- **Use Lix High-Performance Nix**: Replaced default `nix.package` with `pkgs.lixPackageSets.stable.lix`, using overlay to ensure Nix-dependent tools also use Lix for better eval and fetch performance
- **Niri Uses Official Package**: Removed `niri` from flake inputs, now using `pkgs.niri` from NixOS 26.05 official repository
  - Removed `niri.url = "github:YaLTeR/niri/main"` from `flake.nix`
  - Updated `modules/desktops/niri.nix` to use `pkgs.niri` instead of `inputs.niri.packages.x86_64-linux.niri`

## [v0.0.1] - 2026-06-11

### Added

- **Unified Theme Configuration Module** (`unified-theme.nix`)
  - GTK, Qt, Hyprland, Niri, Noctalia-Shell, DMS-Shell, SDDM share the same color scheme and icon style
  - Theme: Adwaita-dark (dark mode) / Adwaita (light mode)
  - Icons: Papirus-Dark / Papirus
  - Font: Noto Sans CJK SC 11pt (Chinese support)
  - Window borders: green for active windows (rgba(34, 197, 94)), gray for inactive windows (rgba(71, 85, 105))
- **Automatic Wallpaper Color Extraction System** (pywal)
  - Supports extracting colors from wallpaper and applying to terminal, shell, and editor
  - Created `scripts/wallpaper-color.sh` script
  - Command aliases: `wp-color`, `wp-random`, `wp-apply`, `wp-list`
- **Day/Night Theme Auto-switching**
  - Supports automatic switching between light/dark themes based on time (6:00-18:00 as daytime)
  - Command line tools: `theme-auto`, `theme-dark`, `theme-light`
  - Configurable day/night switching times
- **Terminal Emulators**: Added kitty and foot terminals (alongside alacritty)
- **User-level C/C++ Development Support**: clangd, clang-tools, cmake, ninja, gdb, lldb
- **Optimized `host-template/configuration.nix`**: Added optional module comments for better effectiveness
- **Nextcloud Client**: Added `nextcloud-client` package at user level for cloud file sync
- **Integrated Nemo-related packages at user level**: nemo, nemo-extensions, evince, eog managed in `home/common/apps.nix`
- **Default terminal changed to foot**: Changed default terminal from kitty to foot for Hyprland and Niri (lightweight high-performance terminal)
- **Dynamic Desktop Environment Identification**: `unified-theme.nix` supports automatic `XDG_CURRENT_DESKTOP` environment variable based on window manager
- **Refactored Host-specific Package Configuration**: Moved desktop/laptop specific packages from `install.sh` to separate user-level configuration files
- **Separated System-level and User-level Configuration**: `/hosts/` directory contains only system-level configs, `/home/hosts/` contains user-level configs
- **Desktop Configuration Module** (`modules/desktops/desktop.nix`): Supports dynamic selection of window manager (hyprland/niri), desktop shell (dms/noctalia), and polkit agent (kde/hyprland) without modifying imports
- **Mouse Side Button Support**: Added `pass` bindings (Button 8/9) in Hyprland for proper back/forward handling in applications like Nemo and Firefox
- **Updated Qt Package Names**: Adapted to NixOS 26.05 package repository (`adwaita-qt` → `qt6Packages.adwaita-qt`, `qt6-multimedia` → `qt6Packages.qtmultimedia`, `fcitx5-qt` → `qt6Packages.fcitx5-qt`, `qtwayland` → `qt6Packages.qtwayland`)

### Changed

- Renamed `display-manager.nix` to `sddm.nix` for future expansion to other display managers (e.g., LightDM, GDM)
- Removed X11 support from fcitx5, keeping only Wayland support
- Moved `input-method.nix` from `hardware/` directory to `modules/` root directory
- Removed podman, keeping only docker (for desktop use)
- Replaced Thunar with Nemo (supports PDF/image preview)
- Replaced Wofi with Rofi (better Wayland support)
- Replaced Exa with Eza (exa is deprecated)
- Replaced LibreOffice with WPS Office CN (Chinese version with better Chinese support)
- **Optimized Font Configuration**
  - Created separate `modules/system/fonts.nix` module, separating font config from theme config
  - Default font uses English (Noto Sans) with FontConfig fallback for Chinese
  - Added WPS Office CN font alias mappings (SimSun, SimHei, Microsoft YaHei, etc.)
  - Installed complete Chinese fonts: Noto CJK, Source Han, WenQuanYi
- Removed Waybar, using window manager built-in status bar
- **Optimized Module Structure, Removed Duplicate Package Installations**
  - Merged duplicate `environment.systemPackages` blocks in `unified-theme.nix`
  - Cleaned up duplicate packages in `hyprland.nix`, `niri.nix` that exist at user level
  - Removed redundant `wallpaper-color.nix` file (content already merged)
- **Refactored Project Structure, Organized Modules by Function**
  - Created `modules/system/` directory for system base configuration
  - Created `modules/services/` directory for network, security, virtualization service configuration
  - Created `modules/input-method/` directory for input method configuration
  - Used `default.nix` as module entry point to simplify import paths
- **Improved Helper Scripts**
  - `scripts/clean.sh`: Added command line argument support, supports cleaning store or old generations separately
  - `scripts/update.sh`: Added automatic build configuration selection based on hostname
  - `scripts/setup-disk.sh`: Added complete command line argument support, supports optional encryption, custom repository URL, passing host type/window manager/desktop shell parameters
  - `scripts/wallpaper-color.sh`: Improved bash detection logic, supports project wallpaper directory and user wallpaper directory, added color output logging functions, supports more wallpaper formats (jpg, jpeg, png, gif, webp)
- **Added Wallpaper Folder**
  - Created `wallpapers/` directory for wallpaper files
  - Default wallpaper is a Chinese-style majestic landscape in deep tones (`default.jpg`)
  - Updated `home/common/shell.nix` to automatically copy wallpaper directory to user directory
  - Updated `modules/desktops/unified-theme.nix` to add automatic wallpaper directory creation support
  - Updated `scripts/wallpaper-color.sh` to support reading wallpapers from project directory, added wallpaper setting and color scheme support for Noctalia-Shell and DMS-Shell
- **Added Wallpaper Change Monitoring Service**
  - Created `scripts/wallpaper-watcher.sh` script to monitor wallpaper changes
  - Created `home/common/wallpaper-watcher.nix` Home Manager module
  - Supports automatic color scheme update when wallpaper is selected via Noctalia-Shell/DMS-Shell interface
- Checked all Nix code against NixOS 26.05 syntax
- **Optimized Mouse Side Button Configuration**: Added `pass` bindings (Button 8/9) in Hyprland for proper back/forward handling in applications like Nemo and Firefox
- **Updated Qt Package Names**: Adapted to NixOS 26.05 package repository (`adwaita-qt` → `qt6Packages.adwaita-qt`, `qt6-multimedia` → `qt6Packages.qtmultimedia`, `fcitx5-qt` → `qt6Packages.fcitx5-qt`)
- **Created Mouse Configuration Module**: `modules/hardware/mouse.nix` documenting mouse button numbering and side button handling strategy

### Fixed

- Fixed fcitx5 package name issues: `fcitx5-chinese-addons` and `fcitx5-configtool` require `qt6Packages` prefix
- Fixed mouse side button Button 8/9 not working: Added `pass` bindings in Hyprland to pass events to applications
- Fixed `exa` command alias in `home/common/shell.nix`, changed to `eza`
- Fixed `qtwayland` package reference, requires `kdePackages` prefix
- Fixed `polkit-kde-agent` package reference, requires `kdePackages.polkit-kde-agent-1`
- Fixed `youruser` placeholder issues in code
- Fixed install.sh and flake.nix host type configuration conflict
- **Fixed invalid `fonts.fontconfig.extraFonts` option in `modules/system/fonts.nix`**: Changed to `fonts.fontconfig.localConf` for XML font alias mapping, moved font packages from `environment.systemPackages` to `fonts.packages`
- **Fixed incomplete configuration generation in `install.sh`**: Added `polkitAgent` option support, initialized `POWER_MANAGEMENT` variable to avoid undefined behavior
- **Fixed duplicate `environment.systemPackages` definition in `modules/desktops/unified-theme.nix`**: Merged into a single `lib.mkAfter` block to avoid NixOS configuration merge conflicts
- **Fixed invalid `programs.language-servers` option in `home/common/dev-lsp.nix`**: Removed non-existent Home Manager option, kept only `home.packages`
- **Fixed invalid `programs.fcitx5` option in `home/common/input.nix`**: Removed non-existent Home Manager option, kept `xdg.configFile` RIME configuration
- **Fixed duplicate `environment.etc` definition in `modules/desktops/unified-theme.nix`**: Merged wallpaper directory and GTK/Qt config files into the same `environment.etc` block

### Removed

- Removed Stylix theme framework
- Removed Xorg tools (xorg.xinit, xorg.xrandr)
- Removed unnecessary display managers (kept SDDM)
- Removed overlays directory (unused)
- Removed all hardware configuration template files (now auto-generated during installation)

## [2026-06-10]

### Added

- Project initialization: Modern configuration repository based on NixOS 26.05
- Hyprland 0.55.2 window manager configuration (managed via hyprnix)
- Niri window manager configuration
- DMS-Shell lightweight desktop shell
- Noctalia-Shell modern desktop integration shell
- Fcitx5 + RIME input method configuration (using oh-my-rime)
- Unified GTK/Qt theme and icon configuration
- Interactive installation script (scripts/install.sh)
- SDDM display manager configuration (Wayland mode only)
- User-level tool configuration (neovim, emacs, yazi, vlc, eza, bat)
- UEFI boot configuration (systemd-boot, keeping 3 boot options)
- Modular architecture: System config, user config, hardware config separated
- Domestic mirror configuration (USTC, Tsinghua, BFSU mirrors) to accelerate binary package downloads
- Installation script supports automatic hardware configuration generation

### Changed

- License changed from MIT to GNU GPL v3.0

### Fixed

- Fixed duplicate package definition issue in `home/common/input.nix`

## [2026-06-09]

### Added

- Completed installation script (scripts/install.sh) development
  - Supports username, hostname, Git information input
  - Supports host type selection (Desktop/Laptop/Server)
  - Supports window manager selection (Hyprland/Niri)
  - Supports desktop shell selection (DMS-Shell/Noctalia-Shell)
  - Automatically generates host and user configurations

### Changed

- Optimized project structure, modularized configuration files
- Updated flake.nix to use `mkHost` function for unified host configuration management

## [2026-06-08]

### Added

- Configured Hyprland using Lua syntax
- Added Niri window manager module
- Added DMS-Shell and Noctalia-Shell modules
- Added unified theme configuration (GTK/Qt/icons)

### Changed

- Removed stylix theme framework

## [2026-06-07]

### Added

- Initialized project structure
- Added basic system modules (common.nix, security.nix, network.nix)
- Added hardware modules (bluetooth, input method)
- Added Home Manager user configuration
