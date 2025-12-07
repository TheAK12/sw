#!/bin/bash
# sw installer script
# Usage: curl -fsSL https://sw.dev/install.sh | bash
#    or: ./install.sh

set -euo pipefail

# Configuration
SW_VERSION="${SW_VERSION:-0.1.0}"
SW_INSTALL_DIR="${SW_INSTALL_DIR:-$HOME/.sw}"
SW_BIN_DIR="${SW_BIN_DIR:-$HOME/.local/bin}"
SW_GITHUB_REPO="your-org/sw"

# Colors (only if terminal supports it)
if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[0;33m'
    BLUE='\033[0;34m'
    NC='\033[0m' # No Color
else
    RED=''
    GREEN=''
    YELLOW=''
    BLUE=''
    NC=''
fi

log_info() { echo -e "${BLUE}[INFO]${NC} $*"; }
log_success() { echo -e "${GREEN}[OK]${NC} $*"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $*" >&2; }

# Detect OS and architecture
detect_platform() {
    OS="$(uname -s)"
    ARCH="$(uname -m)"
    
    case "$OS" in
        Linux)  OS="linux" ;;
        Darwin) OS="darwin" ;;
        *)      log_error "Unsupported OS: $OS"; exit 1 ;;
    esac
    
    case "$ARCH" in
        x86_64|amd64)  ARCH="amd64" ;;
        aarch64|arm64) ARCH="arm64" ;;
        *)             log_error "Unsupported architecture: $ARCH"; exit 1 ;;
    esac
    
    PLATFORM="${OS}-${ARCH}"
    log_info "Detected platform: $PLATFORM"
}

# Detect installed shells
detect_shells() {
    SHELLS=()
    
    if [[ -f "$HOME/.bashrc" ]] || command -v bash &>/dev/null; then
        SHELLS+=("bash")
    fi
    
    if [[ -f "$HOME/.zshrc" ]] || command -v zsh &>/dev/null; then
        SHELLS+=("zsh")
    fi
    
    if [[ -d "$HOME/.config/fish" ]] || command -v fish &>/dev/null; then
        SHELLS+=("fish")
    fi
    
    log_info "Detected shells: ${SHELLS[*]}"
}

# Download and install binaries
install_binaries() {
    log_info "Creating directories..."
    mkdir -p "$SW_INSTALL_DIR"/{bin,shell}
    mkdir -p "$SW_BIN_DIR"
    
    log_info "Downloading sw binaries for $PLATFORM..."
    
    # Try to download prebuilt binary
    DOWNLOAD_URL="https://github.com/${SW_GITHUB_REPO}/releases/download/v${SW_VERSION}/sw-${PLATFORM}.tar.gz"
    
    if command -v curl &>/dev/null; then
        if curl -fsSL "$DOWNLOAD_URL" -o "/tmp/sw.tar.gz" 2>/dev/null; then
            log_info "Extracting binaries..."
            tar -xzf "/tmp/sw.tar.gz" -C "$SW_INSTALL_DIR/bin"
            rm "/tmp/sw.tar.gz"
        else
            log_warn "Prebuilt binary not available, will build from source"
            build_from_source
            return
        fi
    elif command -v wget &>/dev/null; then
        if wget -q "$DOWNLOAD_URL" -O "/tmp/sw.tar.gz" 2>/dev/null; then
            log_info "Extracting binaries..."
            tar -xzf "/tmp/sw.tar.gz" -C "$SW_INSTALL_DIR/bin"
            rm "/tmp/sw.tar.gz"
        else
            log_warn "Prebuilt binary not available, will build from source"
            build_from_source
            return
        fi
    else
        log_error "Neither curl nor wget found. Please install one of them."
        exit 1
    fi
    
    # Create symlink in bin directory
    ln -sf "$SW_INSTALL_DIR/bin/sw" "$SW_BIN_DIR/sw"
    ln -sf "$SW_INSTALL_DIR/bin/sw-daemon" "$SW_BIN_DIR/sw-daemon"
    
    log_success "Binaries installed"
}

# Build from source (fallback)
build_from_source() {
    log_info "Building from source..."
    
    # Check for build dependencies
    if ! command -v cmake &>/dev/null; then
        log_error "cmake not found. Please install cmake to build from source."
        exit 1
    fi
    
    if ! command -v g++ &>/dev/null && ! command -v clang++ &>/dev/null; then
        log_error "C++ compiler not found. Please install g++ or clang++."
        exit 1
    fi
    
    # Clone and build
    TEMP_DIR=$(mktemp -d)
    trap "rm -rf $TEMP_DIR" EXIT
    
    log_info "Cloning repository..."
    git clone --depth 1 "https://github.com/${SW_GITHUB_REPO}.git" "$TEMP_DIR/sw"
    
    log_info "Building..."
    cd "$TEMP_DIR/sw"
    cmake -B build -DCMAKE_BUILD_TYPE=Release
    cmake --build build -j "$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"
    
    log_info "Installing binaries..."
    cp build/sw "$SW_INSTALL_DIR/bin/"
    cp build/sw-daemon "$SW_INSTALL_DIR/bin/"
    
    ln -sf "$SW_INSTALL_DIR/bin/sw" "$SW_BIN_DIR/sw"
    ln -sf "$SW_INSTALL_DIR/bin/sw-daemon" "$SW_BIN_DIR/sw-daemon"
    
    log_success "Built and installed from source"
}

# Install shell integration files
install_shell_files() {
    log_info "Installing shell integration files..."
    
    # Download shell integration scripts
    for shell in bash zsh fish; do
        case $shell in
            bash|zsh) EXT="sh" ;;
            fish)     EXT="fish" ;;
        esac
        
        # Copy from installed location or download
        if [[ -f "$SW_INSTALL_DIR/bin/../shell/${shell}.${EXT}" ]]; then
            cp "$SW_INSTALL_DIR/bin/../shell/${shell}.${EXT}" "$SW_INSTALL_DIR/shell/"
        else
            # Fallback: create minimal integration
            cat > "$SW_INSTALL_DIR/shell/${shell}.${EXT}" << 'SHELL_EOF'
# sw shell integration - minimal fallback
# Full version available at https://github.com/your-org/sw
SHELL_EOF
        fi
    done
    
    log_success "Shell integration files installed"
}

# Marker for shell config
SW_MARKER_START="# >>> sw shell integration >>>"
SW_MARKER_END="# <<< sw shell integration <<<"

# Configure shell
configure_shell() {
    local shell=$1
    local config_file=""
    local source_line=""
    
    case $shell in
        bash)
            config_file="$HOME/.bashrc"
            source_line='[ -f ~/.sw/shell/bash.sh ] && source ~/.sw/shell/bash.sh'
            ;;
        zsh)
            config_file="$HOME/.zshrc"
            source_line='[ -f ~/.sw/shell/zsh.sh ] && source ~/.sw/shell/zsh.sh'
            ;;
        fish)
            config_file="$HOME/.config/fish/config.fish"
            source_line='test -f ~/.sw/shell/fish.fish && source ~/.sw/shell/fish.fish'
            mkdir -p "$HOME/.config/fish"
            ;;
    esac
    
    # Check if already configured
    if grep -q "$SW_MARKER_START" "$config_file" 2>/dev/null; then
        log_info "$shell: Already configured"
        return
    fi
    
    # Backup existing config
    if [[ -f "$config_file" ]]; then
        cp "$config_file" "${config_file}.sw-backup.$(date +%Y%m%d%H%M%S)"
        log_info "$shell: Backed up $config_file"
    fi
    
    # Add integration
    cat >> "$config_file" << EOF

$SW_MARKER_START
$source_line
$SW_MARKER_END
EOF
    
    log_success "$shell: Configured"
}

# Initialize database
init_database() {
    log_info "Initializing database..."
    
    # The daemon will create the database on first run
    # Just ensure the directory exists
    mkdir -p "$SW_INSTALL_DIR"
    
    log_success "Database directory ready"
}

# Setup systemd service (Linux only)
setup_daemon_service() {
    if [[ "$OS" != "linux" ]]; then
        return
    fi
    
    log_info "Setting up daemon service..."
    
    # User systemd service
    SYSTEMD_DIR="$HOME/.config/systemd/user"
    mkdir -p "$SYSTEMD_DIR"
    
    cat > "$SYSTEMD_DIR/sw-daemon.service" << EOF
[Unit]
Description=sw - Terminal Workflow Assistant Daemon
After=default.target

[Service]
Type=simple
ExecStart=$SW_BIN_DIR/sw-daemon
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
EOF
    
    # Enable and start
    if command -v systemctl &>/dev/null; then
        systemctl --user daemon-reload
        systemctl --user enable sw-daemon.service
        systemctl --user start sw-daemon.service
        log_success "Daemon service enabled and started"
    else
        log_warn "systemctl not found. You'll need to start the daemon manually."
    fi
}

# Main installation flow
main() {
    echo ""
    echo "  ███████╗██╗    ██╗"
    echo "  ██╔════╝██║    ██║"
    echo "  ███████╗██║ █╗ ██║   Privacy-First Terminal"
    echo "  ╚════██║██║███╗██║   Workflow Assistant"
    echo "  ███████║╚███╔███╔╝"
    echo "  ╚══════╝ ╚══╝╚══╝    v${SW_VERSION}"
    echo ""
    
    detect_platform
    detect_shells
    
    echo ""
    echo "This installer will:"
    echo "  1. Install sw binaries to $SW_INSTALL_DIR/bin"
    echo "  2. Create symlinks in $SW_BIN_DIR"
    echo "  3. Install shell integration for: ${SHELLS[*]}"
    echo "  4. Initialize the local database"
    echo ""
    
    read -p "Continue? [Y/n]: " -n 1 -r confirm
    echo
    if [[ $confirm =~ ^[Nn]$ ]]; then
        log_info "Installation cancelled"
        exit 0
    fi
    
    install_binaries
    install_shell_files
    init_database
    
    # Configure shells
    echo ""
    echo "Which shells would you like to configure?"
    echo "  1) All detected shells (${SHELLS[*]})"
    echo "  2) Select individually"
    echo "  3) None (manual setup)"
    echo ""
    read -p "Choice [1/2/3]: " -n 1 -r shell_choice
    echo
    
    case $shell_choice in
        1)
            for shell in "${SHELLS[@]}"; do
                configure_shell "$shell"
            done
            ;;
        2)
            for shell in "${SHELLS[@]}"; do
                read -p "Configure $shell? [y/N]: " -n 1 -r
                echo
                if [[ $REPLY =~ ^[Yy]$ ]]; then
                    configure_shell "$shell"
                fi
            done
            ;;
        *)
            log_info "Skipping shell configuration"
            ;;
    esac
    
    # Setup daemon
    setup_daemon_service
    
    echo ""
    log_success "Installation complete!"
    echo ""
    echo "Next steps:"
    echo "  1. Restart your shell or run: source ~/.bashrc (or ~/.zshrc)"
    echo "  2. Check status: sw status"
    echo "  3. After some usage, view suggestions: sw suggest"
    echo "  4. Enable guard mode: sw_guard_on"
    echo ""
    echo "Documentation: https://github.com/${SW_GITHUB_REPO}"
    echo ""
    
    # Check if PATH includes bin dir
    if [[ ":$PATH:" != *":$SW_BIN_DIR:"* ]]; then
        log_warn "$SW_BIN_DIR is not in your PATH"
        echo "Add this to your shell config:"
        echo "  export PATH=\"\$PATH:$SW_BIN_DIR\""
    fi
}

# Uninstall function
uninstall() {
    echo ""
    log_info "Uninstalling sw..."
    
    # Stop daemon
    if command -v systemctl &>/dev/null; then
        systemctl --user stop sw-daemon.service 2>/dev/null || true
        systemctl --user disable sw-daemon.service 2>/dev/null || true
        rm -f "$HOME/.config/systemd/user/sw-daemon.service"
    fi
    
    # Remove shell integrations
    for config_file in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.config/fish/config.fish"; do
        if [[ -f "$config_file" ]] && grep -q "$SW_MARKER_START" "$config_file"; then
            sed -i.bak "/$SW_MARKER_START/,/$SW_MARKER_END/d" "$config_file"
            log_info "Removed integration from $config_file"
        fi
    done
    
    # Remove binaries
    rm -f "$SW_BIN_DIR/sw" "$SW_BIN_DIR/sw-daemon"
    
    # Ask about data
    read -p "Remove all data (~/.sw)? [y/N]: " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        rm -rf "$SW_INSTALL_DIR"
        log_info "Data removed"
    else
        log_info "Data preserved at $SW_INSTALL_DIR"
    fi
    
    log_success "Uninstallation complete"
}

# Parse arguments
case "${1:-}" in
    --uninstall)
        uninstall
        ;;
    --help)
        echo "Usage: $0 [--uninstall]"
        echo ""
        echo "Environment variables:"
        echo "  SW_VERSION      - Version to install (default: $SW_VERSION)"
        echo "  SW_INSTALL_DIR  - Installation directory (default: ~/.sw)"
        echo "  SW_BIN_DIR      - Binary symlink directory (default: ~/.local/bin)"
        ;;
    *)
        main
        ;;
esac
