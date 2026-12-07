# Security and OWASP Alignment

This project packages upstream Goose Desktop for Fedora Asahi. It does not claim formal OWASP certification. The controls below document how the build and release process addresses risks relevant to the [OWASP Top 10:2025](https://owasp.org/Top10/2025/) and software supply-chain security.

## Supported releases

Only the newest GitHub release is actively maintained. Report vulnerabilities privately through GitHub Security Advisories for this repository. For vulnerabilities in Goose itself, use the upstream Goose security process.

## Build and release controls

- **A01:2025 Broken Access Control:** releases are published through an authenticated GitHub account; build containers run as an unprivileged user. No credentials are passed into the build container.
- **A02:2025 Security Misconfiguration:** the workflow is aarch64-only, fails on dirty upstream source, rejects undersized Podman VMs before compilation, normalizes unsafe write permissions, and validates RPM metadata and desktop integration.
- **A03:2025 Software Supply Chain Failures:** the Fedora base is pinned to an official arm64 image digest; pnpm is pinned and its registry tarball SHA-512 is verified; Node dependencies install from the committed pnpm lockfile with `--frozen-lockfile`; Rust uses upstream `Cargo.lock`; unused Ruby/FPM dependencies were removed. Upstream dependency updates still require review and periodic rebuilds.
- **A04:2025 Cryptographic Failures:** every release includes a SHA-256 checksum. Secrets are not embedded in the image, source tree, SPEC, RPM, checksum, or provenance file.
- **A05:2025 Injection:** version and release values are derived from trusted project metadata and validated; shell execution uses strict mode, numeric validation, and quoted paths. User-controlled build arguments are not interpolated into the SPEC.
- **A06:2025 Insecure Design:** upstream source, packaging code, container definition, and generated artifacts are separated. Builds occur in an isolated clean Git worktree and fail if source state is dirty.
- **A07:2025 Authentication Failures:** GitHub release publication uses GitHub CLI authentication and least-necessary repository access; credentials are not stored by this repository.
- **A08:2025 Software or Data Integrity Failures:** provenance records the exact upstream Git commit, Fedora builder version, architecture, RPM iteration, and UTC timestamp. Release checksums permit artifact integrity verification, and build-time version consistency is enforced.
- **A09:2025 Security Logging and Alerting Failures:** persistent build logs record tool versions and failures; release validation records checksum, RPM metadata, dependency resolution, and `rpmlint` results. Known exceptions remain documented.
- **A10:2025 Mishandling of Exceptional Conditions:** scripts use `set -euo pipefail`, validate required tools and architecture, fail closed on dirty source/version mismatch/insufficient VM memory, and document safe recovery after timeout, OOM, or interrupted sessions. An `EXIT` trap removes temporary worktree/list state on success or failure; opt-in cleanup refuses to run against an active recorded build and never removes source or VMs.

## Reproducibility and trust boundaries

The Fedora base image is pinned by digest, pnpm itself is version/integrity pinned, and upstream Rust/Node lockfiles are enforced. Fedora packages are still updated during image construction, so builds are traceable but not guaranteed bit-for-bit reproducible. A future hardening step is to snapshot Fedora repositories and record the complete installed package manifest.

The RPM bundles Electron/Chromium and other upstream binaries. `rpmlint` currently reports the known Chromium `chrome-sandbox` setuid-analysis finding. This project does not patch or disable that sandbox because doing so could weaken or break Electron runtime security.

SHA-256 checksums detect corruption but are not signatures. GitHub account/repository security remains part of the trust boundary. RPM signing and key distribution are future hardening opportunities.

## Verification performed for each release

- SHA-256 checksum verification
- provenance review against the upstream Git commit
- RPM metadata and required payload inspection
- Fedora dependency-resolution dry run
- `rpmlint` comparison against the documented Electron baseline
- secret scan of tracked packaging files before publication

## Verifying a release

Download the RPM and `SHA256SUMS`, then run:

```bash
sha256sum -c SHA256SUMS
rpm -qip goose-desktop-*.aarch64.rpm
rpm -qlp goose-desktop-*.aarch64.rpm
```

On macOS, use `shasum -a 256 -c SHA256SUMS`.
