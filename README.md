# Goose Desktop RPM Builder for Fedora Asahi (aarch64)

This repository is a **packaging/build orchestration project**.
It is intentionally separate from Goose source code.

## Directory layout

- `source/` — upstream Goose checkout (auto-cloned, ignored by git)
- `container/` — Fedora build container definition
- `scripts/` — build orchestration scripts
- `dist/` — final RPM artifacts

## Goal

Produce Fedora Asahi-compatible (`aarch64`) Goose Desktop RPMs using Podman on macOS.

Builder base image: official Fedora 45 aarch64 image pinned by digest. pnpm is version-pinned and its registry tarball SHA-512 is verified during image construction.

## Prerequisites (macOS)

```bash
brew install podman git
podman machine init   # first time
podman machine start
```

## Build

Run from this project root:

```bash
chmod +x scripts/build-goose-desktop-rpm.sh
./scripts/build-goose-desktop-rpm.sh
```

### Options

- `--no-pull` — build current checked-out Goose source without fetching/pulling
- `--keep-artifacts` — keep existing `dist/*.rpm` before exporting new artifacts
- `--jobs N` — set build parallelism inside container (default: `1`)

### RPM release iteration auto-increment

The script auto-increments the RPM release number for a given Goose desktop version by inspecting existing files in `dist/`, and injects it into the generated SPEC file `Release:` field used by `rpmbuild`:

- `goose-desktop-1.58.0-1.fc45.aarch64.rpm`
- `goose-desktop-1.58.0-2.fc45.aarch64.rpm`
- ...

So each subsequent build of the same version produces the next release (e.g. `-2`, `-3`, etc.).

To preserve this history, use `--keep-artifacts`. If you remove prior files, numbering restarts from `-1`.

Examples:

```bash
./scripts/build-goose-desktop-rpm.sh --no-pull --jobs 1
./scripts/build-goose-desktop-rpm.sh --keep-artifacts
```

### Build time and local AI agents

This is a long-running Rust + Electron build. On Apple Silicon with a 6-CPU/20-GiB Podman VM, a cached-image build with a fresh source clone has been observed at about **18 minutes**. Allow **30–60+ minutes** for cold builds and configure agent/tool timeouts for at least **90 minutes**.

A session timeout does not necessarily mean the build failed. Local LLMs and short-lived agent harnesses should run the build detached, retain logs, and check the existing PID/container before retrying. See [AGENT-BUILD-GUIDE.md](AGENT-BUILD-GUIDE.md) for commands, monitoring, and safe recovery.

## What the script does

1. Clones/updates Goose into `source/goose`
2. Ensures Podman machine is initialized/running (macOS)
3. Builds Fedora builder image from `container/Containerfile`
4. Creates a temporary clean Goose worktree for build isolation
5. Builds the `goose` CLI/backend binary (Rust)
6. Packages Goose Desktop (Electron)
7. Generates a SPEC file and builds an `aarch64` RPM via `rpmbuild`
8. Copies RPM artifacts into `dist/`
9. Cleans temporary worktree

## Output

- `dist/*.rpm` — Fedora Asahi package
- `dist/SHA256SUMS` — SHA-256 integrity checksum
- `dist/BUILD-PROVENANCE.txt` — upstream commit and build-environment provenance

These are the release artifacts for Fedora Asahi.

## Installed paths and desktop integration

The RPM installs:

- App bundle: `/usr/lib/goose`
- Launcher command: `/usr/bin/goose`
- GNOME desktop entry: `/usr/share/applications/goose.desktop`
- App icon: `/usr/share/icons/hicolor/512x512/apps/goose.png`

This makes Goose discoverable in GNOME's application list/search.

## Notes

- The build is pinned to `aarch64` and fails fast on other architectures.
- Some non-fatal platform/engine warnings from pnpm may appear during install/package.

## Rebuild prompts

If you want someone else (or an AI coding agent) to recreate/maintain this project, use the templates in:

- `PROMPTS.md`

## RPM linting (rpmlint)

Run rpmlint using the builder container:

```bash
RPM="$(find dist -maxdepth 1 -name 'goose-desktop-*.aarch64.rpm' -print | sort -V | tail -n1)"
podman run --rm \
  -v "$(pwd)/dist:/dist:Z" \
  localhost/goose-fedora-desktop-builder:45 \
  bash -lc "rpmlint /dist/$(basename "$RPM")"
```

Current expected status for Electron-based Goose Desktop RPMs:

- ✅ Fixed major packaging issues (permissions, license metadata, non-standard prefix/path issues)
- ⚠️ Remaining rpmlint warnings expected for bundled Electron binaries
- ⚠️ Remaining rpmlint error:
  - `missing-call-to-setgroups-before-setuid /usr/lib/goose/chrome-sandbox`

This last error is tied to Chromium/Electron sandbox binary behavior and resolving it would require altering/removing `chrome-sandbox`, which can impact runtime sandboxing behavior. The build keeps the upstream runtime behavior intact.

## Release checklist

1. Build RPM:
   - `./scripts/build-goose-desktop-rpm.sh --jobs 1 --keep-artifacts`
2. Validate metadata:
   - `rpm -qip dist/goose-desktop-*.aarch64.rpm`
3. Validate payload:
   - `rpm -qlp dist/goose-desktop-*.aarch64.rpm`
4. Verify integrity and provenance:
   - `cd dist && shasum -a 256 -c SHA256SUMS`
   - review `dist/BUILD-PROVENANCE.txt`
5. Run `rpmlint` using the command above.
6. Upload the RPM, `SHA256SUMS`, and `BUILD-PROVENANCE.txt` to the GitHub Release tag.

## Cleanup

The build script uses an `EXIT` trap to remove its temporary RPM-list file and isolated Git worktree after success, failure, interruption, or most termination signals. Build containers use `podman run --rm` and are removed when they exit.

Caches, the upstream source checkout, release artifacts, builder image, and Podman VM are retained by default for performance and forensic troubleshooting. To clean stale runtime state safely:

```bash
./scripts/cleanup-build-environment.sh
```

Optional cleanup is explicit:

```bash
./scripts/cleanup-build-environment.sh --old-artifacts
./scripts/cleanup-build-environment.sh --image --build-cache
```

The cleanup script refuses to run while its recorded build PID is active and never removes `source/goose` or Podman machines.

## If build gets killed (OOM)

If you see `Killed` during `cargo build`, increase Podman VM resources:

```bash
podman machine stop
podman machine set --cpus 6 --memory 20480 --disk-size 100
podman machine start
```

Then rerun with low parallelism:

```bash
./scripts/build-goose-desktop-rpm.sh --jobs 1
```


## Security

See [SECURITY.md](SECURITY.md) for vulnerability reporting, trust boundaries, artifact verification, and the project's OWASP Top 10 alignment. This is a documented risk-control mapping, not a claim of formal OWASP certification.

## License

This project is open source under the **Apache License 2.0** (same as Goose).
See [LICENSE](LICENSE).
