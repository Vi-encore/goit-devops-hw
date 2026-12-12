#!/usr/bin/env bash
#
# install_dev_tools.sh
#
# Installs the basic DevOps toolset on Ubuntu / Debian:
#   - Docker Engine
#   - Docker Compose (v2 plugin)
#   - Python 3.9+ (with pip and venv)
#   - Django (via pip)
#
# Every tool is checked first: if it is already installed, the step is skipped.
#
# Usage:
#   chmod u+x install_dev_tools.sh
#   ./install_dev_tools.sh

set -euo pipefail

readonly MIN_PYTHON_MAJOR=3
readonly MIN_PYTHON_MINOR=9

# ---------- Output helpers ----------

info()    { printf '\033[1;34m[INFO]\033[0m %s\n' "$*"; }
success() { printf '\033[1;32m[ OK ]\033[0m %s\n' "$*"; }
skip()    { printf '\033[1;33m[SKIP]\033[0m %s\n' "$*"; }
error()   { printf '\033[1;31m[ERR ]\033[0m %s\n' "$*" >&2; }

# ---------- Privileges ----------

# Use sudo only when the script is not run as root.
if [[ "${EUID}" -eq 0 ]]; then
    SUDO=""
else
    if ! command -v sudo >/dev/null 2>&1; then
        error "sudo is not installed. Run this script as root or install sudo."
        exit 1
    fi
    SUDO="sudo"
fi

# The user who will use Docker and Django (not root when run via sudo).
TARGET_USER="${SUDO_USER:-$(id -un)}"
TARGET_HOME="$(getent passwd "${TARGET_USER}" | cut -d: -f6)"

# ---------- OS detection ----------

if [[ ! -r /etc/os-release ]]; then
    error "Cannot detect the OS: /etc/os-release not found."
    exit 1
fi

# shellcheck source=/dev/null
. /etc/os-release

case "${ID}" in
    ubuntu | debian) ;;
    *)
        error "Unsupported OS '${ID}'. This script supports Ubuntu and Debian only."
        exit 1
        ;;
esac

info "Detected OS: ${PRETTY_NAME}"

# ---------- apt helpers ----------

APT_UPDATED=false

apt_update_once() {
    if [[ "${APT_UPDATED}" == false ]]; then
        info "Updating the package index..."
        ${SUDO} apt-get update -qq
        APT_UPDATED=true
    fi
}

apt_install() {
    apt_update_once
    ${SUDO} env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$@"
}

# ---------- Docker ----------

add_docker_repository() {
    local codename="${VERSION_CODENAME}"
    local keyring="/etc/apt/keyrings/docker.asc"
    local repo_url="https://download.docker.com/linux/${ID}"

    apt_install ca-certificates curl

    info "Adding the official Docker apt repository..."
    ${SUDO} install -m 0755 -d /etc/apt/keyrings
    ${SUDO} curl -fsSL "${repo_url}/gpg" -o "${keyring}"
    ${SUDO} chmod a+r "${keyring}"

    ${SUDO} tee /etc/apt/sources.list.d/docker.sources >/dev/null <<EOF
Types: deb
URIs: ${repo_url}
Suites: ${codename}
Components: stable
Signed-By: ${keyring}
EOF

    APT_UPDATED=false
}

install_docker() {
    if command -v docker >/dev/null 2>&1; then
        skip "Docker is already installed: $(docker --version)"
        return
    fi

    info "Installing Docker..."
    add_docker_repository
    apt_install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    # Start Docker now and on every boot (only where systemd is running).
    if [[ -d /run/systemd/system ]]; then
        ${SUDO} systemctl enable --now docker
    fi

    # Allow the user to run docker without sudo (applies after re-login).
    if [[ "${TARGET_USER}" != "root" ]]; then
        ${SUDO} usermod -aG docker "${TARGET_USER}"
        info "User '${TARGET_USER}' was added to the 'docker' group. Log out and back in to use docker without sudo."
    fi

    success "Docker installed: $(docker --version)"
}

# ---------- Docker Compose ----------

install_docker_compose() {
    if docker compose version >/dev/null 2>&1; then
        skip "Docker Compose is already installed: $(docker compose version)"
        return
    fi

    if command -v docker-compose >/dev/null 2>&1; then
        skip "Docker Compose (standalone) is already installed: $(docker-compose --version)"
        return
    fi

    info "Installing Docker Compose plugin..."
    # The plugin comes from the Docker repository; add it if Docker was installed another way.
    if [[ ! -f /etc/apt/sources.list.d/docker.sources ]]; then
        add_docker_repository
    fi
    apt_install docker-compose-plugin

    success "Docker Compose installed: $(docker compose version)"
}

# ---------- Python ----------

# Returns 0 if the given interpreter exists and is at least MIN_PYTHON version.
python_is_recent() {
    "$1" -c "import sys; sys.exit(0 if sys.version_info >= (${MIN_PYTHON_MAJOR}, ${MIN_PYTHON_MINOR}) else 1)" \
        >/dev/null 2>&1
}

install_python() {
    if command -v python3 >/dev/null 2>&1 && python_is_recent python3; then
        skip "Python is already installed: $(python3 --version)"
    else
        info "Installing Python ${MIN_PYTHON_MAJOR}.${MIN_PYTHON_MINOR}+..."
        apt_install python3

        if ! python_is_recent python3; then
            error "Python $(python3 --version 2>&1) is older than ${MIN_PYTHON_MAJOR}.${MIN_PYTHON_MINOR}. Upgrade your OS release."
            exit 1
        fi
        success "Python installed: $(python3 --version)"
    fi

    # pip is needed to install Django; venv is handy for future projects.
    if python3 -m pip --version >/dev/null 2>&1; then
        skip "pip is already installed: $(python3 -m pip --version)"
    else
        info "Installing pip and venv..."
        apt_install python3-pip python3-venv
        success "pip installed: $(python3 -m pip --version)"
    fi
}

# ---------- Django ----------

# Runs a command as TARGET_USER, so Django goes into the user's home, not root's.
run_as_target_user() {
    if [[ "$(id -un)" == "${TARGET_USER}" ]]; then
        "$@"
    else
        # We are root here (run via sudo), so sudo is available.
        sudo -u "${TARGET_USER}" -H "$@"
    fi
}

install_django() {
    if run_as_target_user python3 -m django --version >/dev/null 2>&1; then
        skip "Django is already installed: $(run_as_target_user python3 -m django --version)"
        return
    fi

    info "Installing Django via pip for user '${TARGET_USER}'..."

    local pip_args=(install --user django)

    # Ubuntu 23.04+ / Debian 12+ mark the system Python as "externally managed" (PEP 668).
    # A --user install only writes to ~/.local, so it does not touch system packages.
    if compgen -G "/usr/lib/python3*/EXTERNALLY-MANAGED" >/dev/null; then
        pip_args+=(--break-system-packages)
    fi

    run_as_target_user python3 -m pip "${pip_args[@]}"

    success "Django installed: $(run_as_target_user python3 -m django --version)"

    if [[ ":${PATH}:" != *":${TARGET_HOME}/.local/bin:"* ]]; then
        info "Add ~/.local/bin to PATH to use 'django-admin' (a new login shell on Ubuntu does it automatically)."
    fi
}

# ---------- Main ----------

main() {
    install_docker
    install_docker_compose
    install_python
    install_django

    echo
    success "All tools are installed:"
    echo "  - $(docker --version)"
    echo "  - $(docker compose version)"
    echo "  - $(python3 --version)"
    echo "  - Django $(run_as_target_user python3 -m django --version)"
}

main "$@"
