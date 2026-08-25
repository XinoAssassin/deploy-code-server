# Code Server with Tools

A personal development environment image based on the official [`ghcr.io/coder/code-server`](https://github.com/coder/code-server) image, with Node.js 24, Claude Code, and a practical set of CLI tools for daily development and coding agents.

This repository is responsible only for the **image definition and automated publishing**. It does not include a Docker Compose or server-specific deployment configuration. Use the published image in your own Compose file, TrueNAS Apps configuration, or other container platform.

## Image contents

### Base environment

- Base image: `ghcr.io/coder/code-server:latest`
- Node.js source: the latest official Linux binary from the Node.js 24 release line
- GitHub Actions build platform: `linux/amd64`
- Default working directory: `/home/coder`
- Runtime user: the `coder` user inherited from code-server

### Node.js

The latest Node.js release from the selected major version is downloaded directly from `nodejs.org` during the image build. The archive is checked against the official `SHASUMS256.txt` before it is extracted into `/usr/local`.

The default major version is:

```dockerfile
ARG NODE_MAJOR=24
```

The official archive provides:

- `node`
- `npm`
- `npx`
- Node.js headers for native modules

Corepack is installed separately from npm and enabled during the build. Projects can select a pnpm or Yarn version with the `packageManager` field in `package.json`:

```json
{
  "packageManager": "pnpm@10.0.0"
}
```

User-installed global npm packages are stored in:

```text
/home/coder/.local
```

Global npm packages are preserved when `/home/coder` or `/home/coder/.local` is mounted as persistent storage.

### Claude Code

Claude Code is installed with the official native installation script. The default release channel is `stable`:

```dockerfile
ARG CLAUDE_CODE_CHANNEL=stable
```

The installer runs with a temporary home directory during the image build. The resulting native binary is copied to:

```text
/usr/local/bin/claude
```

This keeps the `claude` command available even when the entire `/home/coder` directory is replaced by a volume mount.

After starting the container, run:

```bash
claude
```

Follow the terminal instructions to authenticate. To check the installed version, run:

```bash
claude --version
```

Do not add Anthropic API keys, OAuth credentials, or Claude configuration files to the Dockerfile or Git repository. Persist `/home/coder` if Claude Code authentication and configuration should survive container recreation.

### CLI tools

The upstream code-server image already includes tools such as `git`, `git-lfs`, `ssh`, `curl`, `wget`, `vim`, `nano`, `htop`, `procps`, `sudo`, and `zsh`.

This image additionally installs:

| Purpose | Tools |
| --- | --- |
| File and code search | `rg`, `fd`, `fzf`, `bat`, `file`, `tree` |
| GitHub and file synchronization | `gh`, `patch`, `rsync` |
| Shell validation and formatting | `shellcheck`, `shfmt` |
| JSON, database, and archive handling | `jq`, `sqlite3`, `unzip`, `zip`, `xz` |
| Network diagnostics | `dig`, `ip`, `ss`, `ping`, `nc`, `lsof` |
| Process and system diagnostics | `pstree`, `killall`, `strace`, `tmux` |
| TLS and certificate inspection | `openssl` |
| Native Node.js module compilation | `build-essential`, `python3`, `pkg-config` |

The Debian packages `fd-find` and `bat` provide the commands `fdfind` and `batcat`. The Dockerfile creates the conventional `/usr/local/bin/fd` and `/usr/local/bin/bat` symlinks.

## Key files

```text
.
├── Dockerfile
├── README.md
├── entrypoint.d/
│   └── 10-bootstrap.sh
└── .github/
    ├── dependabot.yml
    └── workflows/
        └── docker.yml
```

- `Dockerfile`: defines code-server, Node.js, Claude Code, and the additional CLI tools.
- `entrypoint.d/10-bootstrap.sh`: runs custom initialization when the container starts.
- `.github/workflows/docker.yml`: builds the image and publishes it to GHCR.
- `.github/dependabot.yml`: checks GitHub Actions and Docker dependencies weekly.

## Local build

Build the image with Node.js 24 and the default Claude Code `stable` channel:

```bash
docker build --pull \
  --tag code-server-with-tools:local \
  .
```

Build with the faster-moving `latest` channel:

```bash
docker build --pull \
  --build-arg CLAUDE_CODE_CHANNEL=latest \
  --tag code-server-with-tools:local \
  .
```

`NODE_MAJOR` selects the Node.js release line, while `CLAUDE_CODE_CHANNEL` can be set to a channel or explicit version supported by the Claude Code installer.

## Local run example

This repository does not provide a fixed Compose configuration. The following commands can be used for a quick local test:

```bash
docker volume create code-server-home

docker run --detach \
  --name code-server \
  --restart unless-stopped \
  --publish 127.0.0.1:8080:8080 \
  --env PASSWORD='replace-with-a-strong-password' \
  --env TZ=Asia/Hong_Kong \
  --volume code-server-home:/home/coder \
  --volume /absolute/path/to/workspace:/develop \
  --workdir /develop \
  code-server-with-tools:local
```

Open:

```text
http://127.0.0.1:8080
```

For production, use your own Compose or TrueNAS configuration and reference the published image:

```yaml
services:
  code-server:
    image: ghcr.io/<github-owner>/code-server-with-tools:latest
```

## Startup initialization

The Dockerfile copies `entrypoint.d` to a fixed location in the image:

```text
/usr/local/share/code-server/entrypoint.d
```

It then sets:

```text
ENTRYPOINTD=/usr/local/share/code-server/entrypoint.d
```

Initialization scripts therefore remain available when `/home/coder` is replaced by a volume mount.

Use the following script for startup tasks such as installing extensions, preparing directories, or updating user configuration:

```text
entrypoint.d/10-bootstrap.sh
```

Startup scripts should be idempotent so that restarting the container does not duplicate or damage configuration.

## GitHub Actions publishing

The workflow runs in the following situations:

- Image-related files are changed and pushed to `main`.
- A `v*` tag, such as `v1.0.0`, is pushed.
- An image-related change is included in a pull request targeting `main`.
- The workflow is started manually with `workflow_dispatch`.
- A scheduled base-image check runs every day at `01:17 UTC`.

For scheduled runs, the workflow calculates a fingerprint from the digest of every Dockerfile `FROM` image:

- The image is rebuilt when a base-image digest changes.
- The build is skipped when the base images have not changed.
- A no-cache build is forced every Monday to refresh Node.js, Claude Code, and Debian packages.

The workflow builds only:

```text
linux/amd64
```

Images are published to:

```text
ghcr.io/<github-owner>/code-server-with-tools
```

Primary image tags:

| Tag | Description |
| --- | --- |
| `latest` | Latest image from the default branch |
| `main` | Image built from the `main` branch |
| `sha-xxxxxxxx` | Image associated with a Git commit |
| `v1.0.0` | Image built from a Git version tag |
| `bases-<fingerprint>` | Internal marker used to detect previously built base-image combinations |

GitHub Actions publishes the image with the repository's `GITHUB_TOKEN`. The workflow requests:

```yaml
permissions:
  contents: read
  packages: write
```

After the first publication, configure the package visibility in GitHub Packages as needed.

## Customizing the image

### Add APT packages

Add packages to the existing installation list in the Dockerfile. Continue using:

```dockerfile
apt-get install -y --no-install-recommends
```

Remove the APT package lists after installation:

```dockerfile
rm -rf /var/lib/apt/lists/*
```

### Add code-server extensions

Extensions can be installed in the Dockerfile:

```dockerfile
RUN code-server --install-extension redhat.vscode-yaml
```

If `/home/coder/.local` is replaced by a volume mount, install extensions idempotently from `entrypoint.d/10-bootstrap.sh` instead.

### Update base images

The Dockerfile currently tracks the following base image:

```text
ghcr.io/coder/code-server:latest
```

Node.js is downloaded from the official Node.js release archive using `NODE_MAJOR=24`. Scheduled no-cache builds retrieve the latest release in that major line. For fully reproducible builds, replace the floating code-server tag with an explicit digest and change the Node.js build argument to an explicitly pinned version strategy.

## Security and persistence

- Never bake API keys, access tokens, SSH private keys, or login credentials into the image.
- Do not expose code-server directly to an untrusted network.
- Use Nginx, Caddy, Traefik, or another reverse proxy with HTTPS for external access.
- Persist `/home/coder` to retain code-server settings, Claude Code authentication, and user-level npm tools.
- Mount the development workspace separately, for example at `/develop`.
- When using bind mounts, ensure the host directory UID and GID are compatible with the container user.
