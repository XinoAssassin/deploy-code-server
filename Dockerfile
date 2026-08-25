FROM ghcr.io/coder/code-server:latest

ARG NODE_MAJOR=24
ARG CLAUDE_CODE_CHANNEL=stable

USER root

# Install general-purpose CLI tools and the toolchain required to build native Node.js modules.
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        bat \
        bind9-dnsutils \
        build-essential \
        ca-certificates \
        curl \
        fd-find \
        file \
        fzf \
        gh \
        iproute2 \
        iputils-ping \
        jq \
        lsof \
        netcat-openbsd \
        openssl \
        patch \
        pkg-config \
        psmisc \
        python3 \
        ripgrep \
        rsync \
        shellcheck \
        shfmt \
        sqlite3 \
        strace \
        tmux \
        tree \
        unzip \
        xz-utils \
        zip \
    && ln -sf /usr/bin/fdfind /usr/local/bin/fd \
    && ln -sf /usr/bin/batcat /usr/local/bin/bat \
    && rm -rf /var/lib/apt/lists/*

# Install the latest official Node.js release from the selected major version.
RUN set -eux; \
    case "$(dpkg --print-architecture)" in \
        amd64) node_arch='x64' ;; \
        arm64) node_arch='arm64' ;; \
        *) echo 'Unsupported architecture' >&2; exit 1 ;; \
    esac; \
    node_version="$( \
        curl -fsSL https://nodejs.org/dist/index.json \
            | jq -er --arg prefix "v${NODE_MAJOR}." \
                '[.[] | select(.version | startswith($prefix))][0].version' \
    )"; \
    node_archive="node-${node_version}-linux-${node_arch}.tar.xz"; \
    curl -fsSL "https://nodejs.org/dist/${node_version}/${node_archive}" \
        -o "/tmp/${node_archive}"; \
    curl -fsSL "https://nodejs.org/dist/${node_version}/SHASUMS256.txt" \
        -o /tmp/SHASUMS256.txt; \
    (cd /tmp \
        && awk -v file="$node_archive" '$2 == file { print }' SHASUMS256.txt \
            | sha256sum -c -); \
    tar -xJf "/tmp/${node_archive}" \
        -C /usr/local \
        --strip-components=1 \
        --no-same-owner; \
    rm -f "/tmp/${node_archive}" /tmp/SHASUMS256.txt; \
    node --version; \
    npm --version; \
    npx --version

# Install Claude Code with the official native installer and keep it outside the mounted home directory.
RUN install_home="$(mktemp -d)" \
    && curl -fsSL https://claude.ai/install.sh -o /tmp/install-claude.sh \
    && HOME="$install_home" bash /tmp/install-claude.sh "$CLAUDE_CODE_CHANNEL" \
    && claude_binary="$(find "$install_home/.local/share/claude/versions" \
        -mindepth 1 -maxdepth 1 -type f -print -quit)" \
    && test -n "$claude_binary" \
    && install -m 0755 "$claude_binary" /usr/local/bin/claude \
    && rm -rf "$install_home" /tmp/install-claude.sh \
    && claude --version

# Store user-installed Node.js packages in the persistent home directory.
ENV NPM_CONFIG_PREFIX=/home/coder/.local \
    PATH=/home/coder/.local/bin:${PATH}

# Install Corepack, enable the pnpm and Yarn shims, and verify the Node.js toolchain.
RUN rm -f \
        /usr/local/bin/corepack \
        /usr/local/bin/pnpm \
        /usr/local/bin/pnpx \
        /usr/local/bin/yarn \
        /usr/local/bin/yarnpkg \
    && npm install --global --prefix /usr/local --no-audit --no-fund corepack@latest \
    && corepack enable \
    && node --version \
    && npm --version \
    && npx --version \
    && corepack --version

# Keep initialization scripts outside the mounted home directory.
COPY --chown=root:root entrypoint.d/ /usr/local/share/code-server/entrypoint.d/
RUN find /usr/local/share/code-server/entrypoint.d \
        -type f \
        -name '*.sh' \
        -exec chmod 755 {} \;

ENV ENTRYPOINTD=/usr/local/share/code-server/entrypoint.d

USER coder
WORKDIR /home/coder

# Extensions can be preinstalled here. Mounting /home/coder/.local will hide extensions baked into the image.
# In that case, install them idempotently from entrypoint.d instead.
# RUN code-server --install-extension redhat.vscode-yaml
