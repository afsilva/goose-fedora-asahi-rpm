# Long-Running Build Guide for Local Agents

Goose Desktop is a large Rust + Electron application. A successful build can be quiet for long periods while Cargo compiles or links, so an agent or harness must not interpret a tool timeout as proof that the build failed.

## Expected duration

Observed on Apple Silicon with a Fedora 45 aarch64 Podman VM configured with 6 CPUs, 20 GiB RAM, and `--jobs 1`:

- Cached builder image, fresh Goose clone: approximately **18 minutes**
- Warm source/dependency caches: often **15–30 minutes**
- Cold image/dependency build: allow **30–60+ minutes**
- Slower storage/network or upstream dependency changes can take longer

Use an execution timeout of at least **90 minutes**. Two hours is a safer default for local LLM harnesses that impose hard tool-call deadlines.

## Recommended foreground command

If the harness supports a sufficiently long timeout:

```bash
./scripts/build-goose-desktop-rpm.sh --jobs 1 --keep-artifacts \
  2>&1 | tee build.log
```

Do not increase Cargo jobs merely to make output appear more active. Higher concurrency increases memory use and can trigger an OOM kill during final linking.

## Detached execution for short-lived sessions

When the agent session or tool call may expire, start the build independently of the session:

```bash
mkdir -p .run
nohup ./scripts/build-goose-desktop-rpm.sh --jobs 1 --keep-artifacts \
  > .run/build.log 2>&1 &
echo $! > .run/build.pid
```

The `.run/` directory is ignored by Git.

Check status without restarting the build:

```bash
PID="$(cat .run/build.pid)"
if kill -0 "$PID" 2>/dev/null; then
  echo "Build still running (PID $PID)"
  tail -n 40 .run/build.log
else
  echo "Build process exited"
  tail -n 100 .run/build.log
fi
```

Follow progress interactively:

```bash
tail -f .run/build.log
```

## Agent behavior rules

1. **Start only one build.** Before launching, check `.run/build.pid`, `pgrep -f build-goose-desktop-rpm.sh`, and `podman ps`.
2. **Do not restart because output is quiet.** Rust compilation/linking may produce no output for several minutes.
3. **Treat a harness timeout as unknown state.** Check the PID, log, Podman containers, and `dist/` before retrying.
4. **Do not delete `source/goose`, Cargo caches, Podman images, or the temporary worktree while a build is running.**
5. **Use `--keep-artifacts`** so release iteration detection can see prior RPMs.
6. **Verify completion by artifacts, not chat/session state.** A successful run creates:
   - `dist/goose-desktop-<version>-<release>.fc45.aarch64.rpm`
   - `dist/SHA256SUMS`
   - `dist/BUILD-PROVENANCE.txt`
7. **Validate before release:** checksum, RPM metadata/payload, Fedora dependency resolution, and `rpmlint`.

## Recovery after interruption

If the shell/tool session ended:

```bash
cat .run/build.pid 2>/dev/null || true
pgrep -af build-goose-desktop-rpm.sh || true
podman ps
find dist -maxdepth 1 -type f -print
```

- If the PID/container is active, monitor it; do not start another build.
- If the process exited successfully and artifacts exist, continue with validation.
- If it failed, inspect the final 100–200 log lines before rerunning.
- A rerun is safe after the process has exited; the script recreates its temporary worktree.

## Resource expectations

Recommended Podman VM settings for current Goose releases:

```bash
podman machine stop
podman machine set --cpus 6 --memory 20480 --disk-size 100
podman machine start
```

A `Killed` message or exit status 137/`SIGKILL` during Cargo usually means the VM needs more memory, not that the source is broken.
