# sw - Fish shell integration
# Source this file from ~/.config/fish/config.fish

# Configuration
set -gx SW_DATA_DIR (test -n "$SW_DATA_DIR" && echo "$SW_DATA_DIR" || echo "$HOME/.sw")
set -gx SW_SOCKET "$SW_DATA_DIR/sw.sock"
set -gx SW_BIN (test -n "$SW_BIN" && echo "$SW_BIN" || echo "sw")
set -gx SW_GUARD_MODE (test -n "$SW_GUARD_MODE" && echo "$SW_GUARD_MODE" || echo "0")
set -gx SW_SESSION_ID ""

# Internal state
set -g _sw_command ""
set -g _sw_command_start_time 0

# Generate session ID on shell start
function _sw_init_session
    if test -r /proc/sys/kernel/random/uuid
        set -gx SW_SESSION_ID (cat /proc/sys/kernel/random/uuid)
    else if command -q uuidgen
        set -gx SW_SESSION_ID (uuidgen)
    else
        set -gx SW_SESSION_ID "$fish_pid-"(date +%s)
    end
end

# Pre-execution hook
function _sw_preexec --on-event fish_preexec
    set -g _sw_command $argv[1]
    set -g _sw_command_start_time (date +%s%3N)
    
    # Guard mode check
    if test "$SW_GUARD_MODE" = "1"; and command -q "$SW_BIN"
        set -l response ("$SW_BIN" guard-check "$_sw_command" --format=shell 2>/dev/null)
        set -l guard_result $status
        
        if test $guard_result -eq 2
            # Risk detected, show warning
            set_color yellow
            echo $response
            set_color normal
            read -P "Proceed? [y/N]: " -l confirm
            if not string match -qi 'y' "$confirm"
                # Cancel by returning error
                set -g _sw_command ""
                return 1
            end
        end
    end
end

# Post-execution hook
function _sw_postexec --on-event fish_postexec
    set -l exit_code $status
    
    # Skip if no command was captured
    test -z "$_sw_command"; and return
    
    # Calculate duration (fish provides $CMD_DURATION in ms)
    set -l duration $CMD_DURATION
    
    # Get current directory
    set -l cwd $PWD
    
    # Get git info (if in a repo)
    set -l git_root ""
    set -l git_branch ""
    set -l git_dirty ""
    
    if git rev-parse --is-inside-work-tree &>/dev/null
        set git_root (git rev-parse --show-toplevel 2>/dev/null)
        set git_branch (git symbolic-ref --short HEAD 2>/dev/null; or git rev-parse --short HEAD 2>/dev/null)
        if test -n "(git status --porcelain 2>/dev/null | head -1)"
            set git_dirty "1"
        end
    end
    
    # Log asynchronously
    if command -q "$SW_BIN"
        fish -c "
            $SW_BIN log \
                --cmd '$_sw_command' \
                --exit $exit_code \
                --duration $duration \
                --cwd '$cwd' \
                --session '$SW_SESSION_ID' \
                "(test -n "$git_root" && echo "--git-root '$git_root'")" \
                "(test -n "$git_branch" && echo "--git-branch '$git_branch'")" \
                "(test -n "$git_dirty" && echo "--git-dirty")" \
                2>/dev/null
        " &
        disown
    end
    
    # Clear stored command
    set -g _sw_command ""
end

# Convenience functions
function sw_guard_on
    set -gx SW_GUARD_MODE 1
    set_color green
    echo "sw: Guard mode enabled"
    set_color normal
end

function sw_guard_off
    set -gx SW_GUARD_MODE 0
    set_color yellow
    echo "sw: Guard mode disabled"
    set_color normal
end

function sw_status
    "$SW_BIN" status
end

function sw_suggest
    "$SW_BIN" suggest $argv
end

function sw_stats
    "$SW_BIN" stats $argv
end

# Initialize
_sw_init_session
