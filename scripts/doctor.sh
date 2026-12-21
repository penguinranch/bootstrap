#!/bin/bash
set -uo pipefail

# Unified environment health check and troubleshooting.
# Runs non-interactively on every container start and can be invoked manually.
# Never prompts for input. Reports status, auto-fixes what it can,
# and directs to 'make setup' for the rest.

SCRIPT_DIR="$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=scripts/utils.sh
source "$SCRIPT_DIR/utils.sh"

cd_repo_root

# --strict: exit non-zero on any issue. --ci: exit non-zero only on core
# toolchain issues (git/node/npm/make), since user-environment checks like
# .env, gh auth, and the docker daemon can never pass in a CI runner.
# The default stays exit 0 because doctor runs in postStartCommand, where a
# non-zero exit would abort container startup.
MODE="default"
case "${1:-}" in
    --strict) MODE="strict" ;;
    --ci) MODE="ci" ;;
esac

ISSUES=0
CORE_ISSUES=0

echo ""
echo "🔍 Environment Status"
echo "──────────────────────────────────────"

# --- Load .env and apply git config ---
if [ -f .env ]; then
    if [ -z "$(read_env GIT_NAME)" ] || [ -z "$(read_env GIT_EMAIL)" ]; then
        log_warn ".env file is missing values. Run 'make setup' to configure."
        ISSUES=$((ISSUES + 1))
    else
        log_success ".env file found."
    fi
    safe_export_env .env

    # Apply git config from .env: only inside the container, so a manual
    # 'make doctor' on the host never rewrites the developer's ~/.gitconfig
    # (or silently disables signing they had enabled globally).
    if is_container; then
        if [ -n "${GIT_NAME:-}" ]; then
            git config --global user.name "$GIT_NAME"
        fi
        if [ -n "${GIT_EMAIL:-}" ]; then
            git config --global user.email "$GIT_EMAIL"
        fi
        if [ -n "${SSH_PUBLIC_KEY:-}" ]; then
            git config --global gpg.format ssh
            git config --global user.signingkey "key::${SSH_PUBLIC_KEY}"
            if ssh_signing_available; then
                git config --global commit.gpgsign true
            else
                # agent socket can race container start; never silently
                # disable signing the user had on
                log_warn "SSH agent unavailable: leaving commit.gpgsign unchanged. Re-run 'make doctor' once the agent is up."
            fi
        fi
        if [ -n "${GITHUB_TOKEN:-}" ] && command -v gh &> /dev/null; then
            gh auth setup-git 2>/dev/null || true
        fi
    else
        log_info "Not inside a container: leaving host git config untouched."
    fi
else
    log_warn ".env file not found. Run 'make setup' to configure."
    ISSUES=$((ISSUES + 1))
fi

# --- Git identity ---
GIT_USER=$(git config --global user.name 2>/dev/null || echo "")
GIT_MAIL=$(git config --global user.email 2>/dev/null || echo "")
if [ -n "$GIT_USER" ] && [ -n "$GIT_MAIL" ]; then
    log_success "Git identity: $GIT_USER <$GIT_MAIL>"
else
    log_warn "Git identity not configured."
    ISSUES=$((ISSUES + 1))
fi

# --- SSH commit signing ---
SIGNING_KEY=$(git config --global user.signingkey 2>/dev/null || echo "")
if [ -n "$SIGNING_KEY" ]; then
    if ssh_signing_available; then
        log_success "SSH commit signing enabled (1Password / SSH agent detected)."
    else
        log_info "SSH signing key configured but agent not available: signing disabled."
    fi
else
    log_info "SSH commit signing not configured (optional)."
fi

# --- GitHub CLI ---
if command -v gh &> /dev/null; then
    if gh auth status &> /dev/null; then
        log_success "GitHub CLI authenticated."
    else
        log_warn "GitHub CLI installed but not authenticated. Run 'gh auth login'."
        ISSUES=$((ISSUES + 1))
    fi
else
    log_warn "GitHub CLI not installed."
    ISSUES=$((ISSUES + 1))
fi

# --- AI CLIs ---
if command -v gemini &> /dev/null; then
    log_success "Gemini CLI installed."
else
    log_warn "Gemini CLI not installed."
    ISSUES=$((ISSUES + 1))
fi

if command -v claude &> /dev/null; then
    log_success "Claude CLI installed."
else
    log_warn "Claude CLI not installed."
    ISSUES=$((ISSUES + 1))
fi

# --- Environment variables ---
echo ""
echo "📋 Environment Variables"
echo "──────────────────────────────────────"
for var in GEMINI_API_KEY ANTHROPIC_API_KEY GITHUB_TOKEN; do
    val="${!var:-}"
    if [ -n "$val" ]; then
        log_success "$var is set."
    else
        log_info "$var is not set (optional)."
    fi
done

# --- Script permissions ---
echo ""
echo "🔐 Script Permissions"
echo "──────────────────────────────────────"
PERM_ISSUE=0
# templates/scripts/ only exists in the bootstrap repo; downstream the glob
# stays literal and the -f test skips it
for script in scripts/*.sh templates/scripts/*.sh; do
    if [ -f "$script" ] && [ ! -x "$script" ]; then
        PERM_ISSUE=1
    fi
done
if [ "$PERM_ISSUE" -eq 1 ]; then
    chmod +x scripts/*.sh templates/scripts/*.sh 2>/dev/null || true
    log_success "Fixed missing execute permissions on scripts."
else
    log_success "All scripts have correct permissions."
fi

# --- Git hooks ---
echo ""
echo "🔧 Git Hooks"
echo "──────────────────────────────────────"
if [ -d .githooks ]; then
    if git rev-parse --git-dir >/dev/null 2>&1; then
        git config core.hooksPath .githooks
        chmod +x .githooks/* 2>/dev/null || true
        log_success "Git hooks configured."
    else
        log_warn "Not a git repository: run 'git init' to enable hooks."
        ISSUES=$((ISSUES + 1))
    fi
else
    log_info "No .githooks directory found (configure after setup)."
fi

# --- Scaffold placeholders ---
# Root-level files only: in the bootstrap repo the payload under templates/
# keeps its placeholders on purpose, and the repo's own root files carry none.
echo ""
echo "🏷  Scaffold Placeholders"
echo "──────────────────────────────────────"
PLACEHOLDER_ISSUE=0
check_placeholder() {
    local file=$1 pattern=$2 hint=$3
    if [ -f "$file" ] && grep -qE "$pattern" "$file"; then
        log_warn "$file still contains the $hint placeholder: replace it (see the kickoff checklist in the bootstrap README)."
        PLACEHOLDER_ISSUE=1
    fi
}
check_placeholder Makefile '\{\{PROJECT_NAME\}\}' '{{PROJECT_NAME}}'
check_placeholder .devcontainer/devcontainer.json '\{\{PROJECT_NAME\}\}' '{{PROJECT_NAME}}'
check_placeholder SECURITY.md '\[SECURITY_EMAIL\]' '[SECURITY_EMAIL]'
check_placeholder CODE_OF_CONDUCT.md '\[SECURITY_EMAIL\]' '[SECURITY_EMAIL]'
check_placeholder LICENSE '\[(Year|Full Name)\]' '[Year] / [Full Name]'
check_placeholder .github/CODEOWNERS '@(core-maintainers|tech-leads|devops)' 'team slug'
if [ "$PLACEHOLDER_ISSUE" -eq 1 ]; then
    ISSUES=$((ISSUES + 1))
else
    log_success "No scaffold placeholders remaining."
fi

# --- MCP servers ---
echo ""
echo "🔌 MCP Servers"
echo "──────────────────────────────────────"
if [ ! -f .mcp.json ]; then
    log_info "No .mcp.json: no project-scoped MCP servers to check."
elif ! command -v node &> /dev/null; then
    log_warn "node is not on PATH: cannot check the local MCP servers."
    ISSUES=$((ISSUES + 1))
else
    MCP_COMMANDS="$(local_mcp_commands)"
    if [ -z "$MCP_COMMANDS" ]; then
        log_success "No local MCP servers to install."
    else
        MCP_ISSUE=0
        while IFS= read -r mcp_cmd; do
            [ -n "$mcp_cmd" ] || continue
            if [ ! -x "$mcp_cmd" ]; then
                log_warn "$mcp_cmd is missing: run 'make ai-mcp', then reconnect the servers in your agent session."
                MCP_ISSUE=1
            fi
        done <<< "$MCP_COMMANDS"
        if [ "$MCP_ISSUE" -eq 1 ]; then
            ISSUES=$((ISSUES + 1))
        else
            log_success "Local MCP servers installed."
        fi
    fi
fi

# --- Core tools ---
echo ""
echo "🛠  Core Tools"
echo "──────────────────────────────────────"
for tool in git node npm make; do
    if command -v "$tool" &> /dev/null; then
        log_success "$tool installed."
    else
        log_error "$tool missing."
        ISSUES=$((ISSUES + 1))
        CORE_ISSUES=$((CORE_ISSUES + 1))
    fi
done

if command -v docker &> /dev/null; then
    if docker info &> /dev/null; then
        log_success "docker installed and daemon reachable."
    else
        log_warn "docker installed but daemon unreachable (is Docker running on the host?)."
        ISSUES=$((ISSUES + 1))
    fi
else
    log_info "docker not installed: access to the host Docker daemon is opt-in."
fi

# --- Summary ---
echo ""
echo "──────────────────────────────────────"
if [ "$ISSUES" -gt 0 ]; then
    log_warn "$ISSUES issue(s) found. Run 'make setup' to configure."
else
    log_success "All checks passed."
fi
echo ""

if [ "$MODE" = "strict" ] && [ "$ISSUES" -gt 0 ]; then
    exit 1
fi
if [ "$MODE" = "ci" ] && [ "$CORE_ISSUES" -gt 0 ]; then
    exit 1
fi
exit 0
