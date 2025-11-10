## Nix + nsjail Python Sandbox

This prototype wires together a tiny Python environment that is delivered via Nix and executed through `nsjail`. The jail:

- exposes only the `workspace/` directory (read/write) and a tmpfs-backed `/tmp`
- binds the Nix store read-only so the interpreter and its curated dependencies are available
- drops all existing environment variables and replaces `PATH` with the Python interpreter path
- runs in fresh user, pid, mount, uts, ipc, and network namespaces with loopback disabled

### Contents

- `flake.nix` – provides a dev shell with `nsjail` plus Python 3.12 that only includes `attrs`, `numpy`, and `requests`.
- `config/python-sandbox.cfg` – nsjail configuration template covering namespaces, UID/GID mappings, and resource limits.
- `scripts/run-python-sandbox.sh` – wraps `nsjail`, injects the workspace owner UID/GID (so `/work` remains writable), mounts `/nix/store` read-only, binds `workspace/` to `/work`, and only allows Python entry points that live under `workspace/`.
- `workspace/demo.py` – sample script that uses the allowed dependencies and demonstrates what parts of the sandbox are writable or blocked.

### Usage

```bash
cd /home/bearguy/Code/temp/nsjail-sandbox
sudo nix --extra-experimental-features nix-command --extra-experimental-features flakes develop
./scripts/run-python-sandbox.sh demo.py
```

`nsjail` needs a writable runtime directory such as `/run/user/0`, so if it
is missing run `sudo mkdir -p /run/user/0 && sudo chmod 700 /run/user/0`
before executing the helper. The script also expects execute permission on
every ancestor of `sandbox/rootfs`, so make sure your home directory is at
least `chmod o+x`.

Pass additional arguments after the script name and they will be forwarded to the Python process inside the jail.

### What the demo script exercises

Running `demo.py` now walks through the most interesting safety rails:

- Performs a small numpy computation to confirm the curated packages are usable.
- Attempts to write a file inside `/work` (mirrored to `workspace/sandbox_out.txt` on the host) and reports whether it succeeded; the helper maps the jailed UID/GID to the workspace owner so this should now be writable.
- Attempts to write to `/etc/forbidden.txt`, capturing the expected failure due to read-only + chrooted filesystem.
- Fills `/tmp` with zeroes until the `--mount none:/tmp:tmpfs:size=134217728` ceiling is reached (should fail near 120–130 MiB).
- Attempts outbound TCP to `example.org` and shows the namespace-based network block.
- Tries to allocate a ~1.6 GiB numpy array to illustrate the 1 GiB `rlimit_as` cap (expecting `MemoryError`).

Drop any Python files you want to experiment with into `workspace/`. The helper enforces that targets live inside that directory, so the jailed process cannot escape onto arbitrary host paths.

### Customisation Tips

- **Python deps**: Edit `flake.nix` and change the body of `python312.withPackages`. Any dependency you add there automatically becomes available inside the jail the next time you enter `nix develop`.
- **Resource limits**: See the `rlimit_*` fields in `config/python-sandbox.cfg`. Increase them if your scripts need more memory or CPU time.
- **Workspace path**: If you prefer a different host directory, update the `WORKSPACE` variable near the top of `scripts/run-python-sandbox.sh`.
- **Nsjail switches**: Networking is disabled via `clone_newnet` + `iface_no_lo`.
  The wrapper mounts a 128 MiB tmpfs at `/tmp` via `--mount none:/tmp:tmpfs:size=134217728`.

### Testing Notes

`shellcheck` is not installed globally in this environment, so the wrapper script was not
linted automatically. Running `nix develop` pulls in `shellcheck` and other tools if you want to validate the script further.
