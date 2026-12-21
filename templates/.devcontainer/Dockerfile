FROM mcr.microsoft.com/devcontainers/base:trixie

# a broken curl in the download pipe below must fail the build, not get
# masked by tar's exit status
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# shellcheck backs 'make lint' — the payload ships shell scripts and a
# .shellcheckrc, so without it in the image that lint step has nothing to run
RUN apt-get update && export DEBIAN_FRONTEND=noninteractive \
    && apt-get -y install --no-install-recommends shellcheck \
    && rm -rf /var/lib/apt/lists/*

# gitleaks release assets use x64/arm64, dpkg says amd64/arm64
ARG GITLEAKS_VERSION=8.30.1
# from the release's gitleaks_<version>_checksums.txt — bump alongside the
# version or the build fails closed rather than installing an unknown binary
ARG GITLEAKS_SHA256_X64=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
ARG GITLEAKS_SHA256_ARM64=e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080
RUN arch="$(dpkg --print-architecture)" \
    && case "$arch" in \
        amd64) arch=x64; sha="${GITLEAKS_SHA256_X64}" ;; \
        arm64) sha="${GITLEAKS_SHA256_ARM64}" ;; \
        *) echo "unsupported architecture: ${arch}" >&2; exit 1 ;; \
    esac \
    && curl -fsSL -o /tmp/gitleaks.tar.gz "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_${arch}.tar.gz" \
    && echo "${sha}  /tmp/gitleaks.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/gitleaks.tar.gz -C /usr/local/bin gitleaks \
    && rm /tmp/gitleaks.tar.gz

# actionlint backs the workflow step of 'make lint'; checksums come from the
# release's actionlint_<version>_checksums.txt
ARG ACTIONLINT_VERSION=1.7.12
ARG ACTIONLINT_SHA256_AMD64=8aca8db96f1b94770f1b0d72b6dddcb1ebb8123cb3712530b08cc387b349a3d8
ARG ACTIONLINT_SHA256_ARM64=325e971b6ba9bfa504672e29be93c24981eeb1c07576d730e9f7c8805afff0c6
RUN arch="$(dpkg --print-architecture)" \
    && case "$arch" in \
        amd64) sha="${ACTIONLINT_SHA256_AMD64}" ;; \
        arm64) sha="${ACTIONLINT_SHA256_ARM64}" ;; \
        *) echo "unsupported architecture: ${arch}" >&2; exit 1 ;; \
    esac \
    && curl -fsSL -o /tmp/actionlint.tar.gz "https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}/actionlint_${ACTIONLINT_VERSION}_linux_${arch}.tar.gz" \
    && echo "${sha}  /tmp/actionlint.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/actionlint.tar.gz -C /usr/local/bin actionlint \
    && rm /tmp/actionlint.tar.gz

# [Optional] Uncomment this section to install additional OS packages.
# RUN apt-get update && export DEBIAN_FRONTEND=noninteractive \
#     && apt-get -y install --no-install-recommends <your-package-list-here> \
#     && rm -rf /var/lib/apt/lists/*

# Claude Code and Gemini CLI state each persist on a named volume (see
# devcontainer.json mounts; Claude's dir is additionally pointed here via
# CLAUDE_CONFIG_DIR). Pre-create the dirs owned by vscode so the fresh volumes
# inherit that ownership on first mount instead of coming up root-owned.
RUN mkdir -p /home/vscode/.claude /home/vscode/.gemini \
    && chown vscode:vscode /home/vscode/.claude /home/vscode/.gemini

# Node comes from the devcontainer node feature AFTER this image builds, so
# node/npm are not usable in RUN layers. Install global node modules in
# scripts/setup-ai-tools.sh (postCreateCommand) instead.
