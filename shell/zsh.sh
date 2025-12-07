#!/bin/zsh
# sw - Zsh shell integration
# Source this file from ~/.zshrc

# Configuration
typeset -g SW_DATA_DIR="${SW_DATA_DIR:-$HOME/.sw}"
typeset -g SW_SOCKET="${SW_SOCKET:-$SW_DATA_DIR/sw.sock}"
typeset -g SW_BIN="${SW_BIN:-sw}"
typeset -g SW_GUARD_MODE="${SW_GUARD_MODE:-0}"
typeset -g SW_SESSION_ID=""

# Internal state
typeset -g _sw_command=""
typeset -g _sw_command_start_time=""

# Generate session ID on shell start
_sw_init_session() {
    SW_SESSION_ID="${${:-$(</proc/sys/kernel/random/uuid)}:-$(uuidgen 2>/dev/null):-$$-$(date +%s)}"
    export SW_SESSION_ID
}

# Pre-execution hook
_sw_preexec() {
    # $1 contains the command as typed
    # $2 contains the expanded command
    # $3 contains the full command line
    
    _sw_command="$1"
    _sw_command_start_time=$EPOCHREALTIME
    
    # Guard mode check
    if [[ "$SW_GUARD_MODE" == "1" ]] && (( $+commands[$SW_BIN] )); then
        local response
        response=$("$SW_BIN" guard-check "$_sw_command" --format=shell 2>/dev/null)
        local guard_result=$?
        
        if [[ $guard_result -eq 2 ]]; then
            # Risk detected, show warning
            print -P "%F{yellow}$response%f"
            read -q "confirm?Proceed? [y/N]: "
            echo
            if [[ ! $confirm =~ ^[Yy]$ ]]; then
                # Return non-zero to prevent execution
                return 1
            fi
        fi
    fi
}

# Post-execution hook
_sw_precmd() {
    local exit_code=$?
    
    # Skip if no command was captured
    [[ -z "$_sw_command" ]] && return
    
    # Calculate duration
    local end_time=$EPOCHREALTIME
    local duration=$(( (end_time - _sw_command_start_time) * 1000 ))
    duration=${duration%.*}  # Convert to integer ms
    
    # Get current directory
    local cwd="$PWD"
    
    # Get git info (if in a repo)
    local git_root=""
    local git_branch=""
    local git_dirty=""
    if git rev-parse --is-inside-work-tree &>/dev/null; then
        git_root=$(git rev-parse --show-toplevel 2>/dev/null)
        git_branch=$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null)
        [[ -n "$(git status --porcelain 2>/dev/null | head -1)" ]] && git_dirty="1"
    fi
    
    # Log asynchronously
    {
        if (( $+commands[$SW_BIN] )); then
            "$SW_BIN" log \
                --cmd "$_sw_command" \
                --exit "$exit_code" \
                --duration "$duration" \
                --cwd "$cwd" \
                --session "$SW_SESSION_ID" \
                ${git_root:+--git-root "$git_root"} \
                ${git_branch:+--git-branch "$git_branch"} \
                ${git_dirty:+--git-dirty} \
                2>/dev/null
        fi
    } &!
    
    # Clear stored command
    _sw_command=""
}

# Set up hooks
_sw_setup() {
    # Initialize session
    _sw_init_session
    
    # Add hooks to zsh hook arrays
    autoload -Uz add-zsh-hook
    add-zsh-hook preexec _sw_preexec
    add-zsh-hook precmd _sw_precmd
}

# Convenience functions
sw_guard_on() {
    SW_GUARD_MODE=1
    print -P "%F{green}sw: Guard mode enabled%f"
}

sw_guard_off() {
    SW_GUARD_MODE=0
    print -P "%F{yellow}sw: Guard mode disabled%f"
}

sw_status() {
    "$SW_BIN" status
}

sw_suggest() {
    "$SW_BIN" suggest "$@"
}

sw_stats() {
    "$SW_BIN" stats "$@"
}

# Run setup
_sw_setup
