#!/bin/bash
# sw - Bash shell integration
# Source this file from ~/.bashrc

# Configuration
SW_DATA_DIR="${SW_DATA_DIR:-$HOME/.sw}"
SW_SOCKET="${SW_SOCKET:-$SW_DATA_DIR/sw.sock}"
SW_BIN="${SW_BIN:-sw}"
SW_GUARD_MODE="${SW_GUARD_MODE:-0}"
SW_SESSION_ID=""

# Generate session ID on shell start
_sw_init_session() {
    SW_SESSION_ID=$(cat /proc/sys/kernel/random/uuid 2>/dev/null || uuidgen 2>/dev/null || echo "$$-$(date +%s)")
    export SW_SESSION_ID
}

# Store command before execution
_sw_command=""
_sw_command_start_time=""

# Pre-execution hook - called before each command
_sw_preexec() {
    # Skip if in a subshell or non-interactive
    [[ $BASH_SUBSHELL -gt 0 ]] && return
    [[ ! $- =~ i ]] && return
    
    # Skip empty commands
    [[ -z "$BASH_COMMAND" ]] && return
    
    # Skip our own hooks
    [[ "$BASH_COMMAND" =~ ^_sw_ ]] && return
    [[ "$BASH_COMMAND" =~ ^PROMPT_COMMAND ]] && return
    
    # Store command and start time
    _sw_command="$BASH_COMMAND"
    _sw_command_start_time=$(date +%s%3N 2>/dev/null || date +%s)
    
    # Guard mode check
    if [[ "$SW_GUARD_MODE" == "1" ]] && command -v "$SW_BIN" &>/dev/null; then
        local response
        response=$("$SW_BIN" guard-check "$_sw_command" --format=shell 2>/dev/null)
        local guard_result=$?
        
        if [[ $guard_result -eq 2 ]]; then
            # Risk detected, show warning
            echo "$response"
            read -p "Proceed? [y/N]: " -n 1 -r confirm
            echo
            if [[ ! $confirm =~ ^[Yy]$ ]]; then
                # Cancel command
                _sw_command=""
                return 1
            fi
        fi
    fi
}

# Post-execution hook - called after each command
_sw_precmd() {
    local exit_code=$?
    
    # Skip if no command was captured
    [[ -z "$_sw_command" ]] && return
    
    # Calculate duration
    local end_time
    end_time=$(date +%s%3N 2>/dev/null || date +%s)
    local duration=$((end_time - _sw_command_start_time))
    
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
    
    # Log asynchronously (fire and forget)
    {
        if command -v "$SW_BIN" &>/dev/null; then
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
    } &
    disown 2>/dev/null
    
    # Clear stored command
    _sw_command=""
}

# Set up hooks
_sw_setup() {
    # Initialize session
    _sw_init_session
    
    # Set DEBUG trap for preexec
    trap '_sw_preexec' DEBUG
    
    # Add precmd to PROMPT_COMMAND
    if [[ ! "$PROMPT_COMMAND" =~ _sw_precmd ]]; then
        PROMPT_COMMAND="_sw_precmd${PROMPT_COMMAND:+; $PROMPT_COMMAND}"
    fi
}

# Convenience functions
sw_guard_on() {
    SW_GUARD_MODE=1
    echo "sw: Guard mode enabled"
}

sw_guard_off() {
    SW_GUARD_MODE=0
    echo "sw: Guard mode disabled"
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
