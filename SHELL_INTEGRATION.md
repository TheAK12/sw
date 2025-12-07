# Shell Integration Guide

## Overview

sw integrates with shells using native hook mechanisms. Each shell provides different facilities for intercepting command execution.

## Hook Architecture

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                          Command Lifecycle                                   │
│                                                                              │
│   User types command                                                         │
│         │                                                                    │
│         v                                                                    │
│   ┌─────────────────┐                                                       │
│   │   PRE-EXEC      │  ← Guard mode check (optional, sync)                  │
│   │   Hook          │    Returns: proceed / warn / block                    │
│   └────────┬────────┘                                                       │
│            │                                                                 │
│            v                                                                 │
│   ┌─────────────────┐                                                       │
│   │   Command       │                                                       │
│   │   Execution     │                                                       │
│   └────────┬────────┘                                                       │
│            │                                                                 │
│            v                                                                 │
│   ┌─────────────────┐                                                       │
│   │   POST-EXEC     │  ← Logging (async, fire-and-forget)                   │
│   │   Hook          │    Sends: command, exit_code, duration, cwd, git_info │
│   └─────────────────┘                                                       │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 1. Bash Integration

### Mechanism: DEBUG trap + PROMPT_COMMAND

Bash uses two mechanisms:
- **DEBUG trap**: Runs before each command (for pre-exec)
- **PROMPT_COMMAND**: Runs before displaying the prompt (for post-exec)

### Approach (no copyrighted code, description only)

**Pre-execution hook:**
1. Set a DEBUG trap function that captures `$BASH_COMMAND`
2. The trap function checks if we're in an interactive shell and not in a subshell
3. Store the command in a variable for later reference
4. If guard mode is enabled, call `sw guard-check "$command"` synchronously
5. Based on return code, either proceed or display warning

**Post-execution hook:**
1. In PROMPT_COMMAND, read the stored command variable
2. Capture `$?` (exit code) at the very start before any other commands
3. Call the logging function asynchronously (background with `&`)
4. The logging function sends data to the daemon via the CLI or Unix socket

**Key considerations:**
- The DEBUG trap fires for every simple command, including those in scripts
- Use `$BASH_SUBSHELL` to avoid logging in subshells
- Use `$BASH_INTERACTIVE` or check `$-` for interactive mode
- Store timing with `$SECONDS` or `date +%s%N` for duration

### Installation snippet location
The bash integration script should be sourced from `~/.bashrc` with a single line:
```bash
# Add to ~/.bashrc
[ -f ~/.sw/shell/bash.sh ] && source ~/.sw/shell/bash.sh
```

---

## 2. Zsh Integration

### Mechanism: preexec / precmd hooks

Zsh provides first-class hook arrays:
- **preexec**: Called after command is read, before execution
- **precmd**: Called before each prompt

### Approach

**Pre-execution (preexec):**
1. Add a function to the `preexec_functions` array
2. The function receives the full command line as `$1`
3. Store command and start time in variables
4. If guard mode enabled, call synchronous check

**Post-execution (precmd):**
1. Add a function to the `precmd_functions` array
2. Capture exit code immediately with `$?`
3. Calculate duration from stored start time
4. Send log message asynchronously

**Key advantages of zsh:**
- Native hook support without DEBUG trap complexity
- The `$1` parameter contains the exact command as typed
- `$EPOCHREALTIME` provides high-resolution timestamps

### Installation snippet location
```zsh
# Add to ~/.zshrc
[ -f ~/.sw/shell/zsh.sh ] && source ~/.sw/shell/zsh.sh
```

---

## 3. Fish Integration

### Mechanism: fish_preexec / fish_postexec events

Fish uses an event system:
- **fish_preexec**: Event fired before command execution
- **fish_postexec**: Event fired after command execution

### Approach

**Pre-execution:**
1. Define a function that listens to `fish_preexec` event
2. The command is available via `$argv[1]`
3. Store in a universal or global variable
4. Run guard check if enabled

**Post-execution:**
1. Define a function listening to `fish_postexec` event
2. Access `$status` for exit code
3. Use `$CMD_DURATION` for execution time (fish provides this!)
4. Send async log

**Key advantages of fish:**
- Built-in `$CMD_DURATION` variable
- Clean event system
- `string` builtins for parsing

### Installation snippet location
```fish
# Add to ~/.config/fish/config.fish
if test -f ~/.sw/shell/fish.fish
    source ~/.sw/shell/fish.fish
end
```

---

## 4. Guard Mode Implementation

### Synchronous Risk Check Protocol

When guard mode is enabled, the shell hook must synchronously check risky commands.

```
FLOW:

1. Shell hook captures command before execution
2. Hook calls: sw guard-check "<command>" --format=json
3. CLI connects to daemon socket, sends CMD_PRE_CHECK message
4. Daemon runs risk assessment (< 50ms target)
5. CLI receives response, outputs JSON
6. Hook parses response and decides action

RESPONSE FORMAT:
{
    "allow": true|false,
    "risk_level": 0-4,
    "reasons": ["string"],
    "alternatives": [
        {"original": "rm -rf *", "suggested": "trash *", "reason": "..."}
    ],
    "requires_confirmation": true|false
}

HOOK ACTIONS:
- allow=true, risk_level=0: Proceed silently
- allow=true, risk_level=1: Proceed silently (low risk)
- risk_level=2+, requires_confirmation=true: Show warning, prompt user
- allow=false: Block execution entirely (reserved for critical/impossible)
```

### Warning Display Format

```
┌─────────────────────────────────────────────────────────────────┐
│  ⚠  sw: Risky command detected                                 │
├─────────────────────────────────────────────────────────────────┤
│  Command: rm -rf ./build/*                                      │
│  Risk Level: MEDIUM (2/4)                                       │
│                                                                  │
│  Reasons:                                                        │
│    • Recursive force delete with wildcard                       │
│                                                                  │
│  Safer alternative:                                              │
│    → rm -ri ./build/*  (interactive mode)                       │
│    → trash ./build/*   (recoverable)                            │
│                                                                  │
│  [y] Execute anyway  [n] Cancel  [a] Use alternative            │
└─────────────────────────────────────────────────────────────────┘
```

### Shell-Specific Confirmation Handling

**Bash/Zsh:**
```
# Pseudocode for confirmation
prompt_confirmation() {
    response=$(sw guard-check "$1" --format=json)
    requires_confirm=$(echo "$response" | jq -r '.requires_confirmation')
    
    if [ "$requires_confirm" = "true" ]; then
        display_warning "$response"
        read -p "Proceed? [y/n/a]: " choice
        case $choice in
            y|Y) return 0 ;;  # Proceed
            a|A) 
                # Get first alternative and execute that instead
                alt=$(echo "$response" | jq -r '.alternatives[0].suggested')
                eval "$alt"
                return 1 ;;  # Don't run original
            *) return 1 ;;    # Cancel
        esac
    fi
    return 0
}
```

**Fish:**
```
# Fish uses read -P for prompts
# Similar logic with fish syntax
```

---

## 5. Async Logging Implementation

### Non-Blocking Log Submission

To minimize shell latency, logging must be asynchronous.

**Option A: Background subprocess**
```bash
# Bash example (conceptual)
_sw_log_async() {
    (sw log --cmd "$1" --exit "$2" --duration "$3" --cwd "$4" &) 2>/dev/null
}
```
Pros: Simple, works everywhere
Cons: Process spawn overhead (~5-10ms)

**Option B: Direct socket write**
```bash
# Write directly to Unix socket without spawning process
_sw_log_direct() {
    # Construct minimal MessagePack/JSON payload
    # Write to socket in background
    printf '{"t":"log","c":"%s","e":%d}\n' "$1" "$2" > ~/.sw/sw.sock &
}
```
Pros: Faster (~1-2ms)
Cons: More complex, needs socket handling in shell

**Option C: Named pipe (FIFO)**
```bash
# Daemon reads from FIFO, shell writes are non-blocking
echo "$payload" > ~/.sw/sw.fifo
```
Pros: Very fast, no process spawn
Cons: Requires FIFO setup, potential blocking if full

### Recommended: Hybrid Approach

1. **Primary**: Direct socket write for simple log messages
2. **Fallback**: Background CLI call if socket unavailable
3. **Buffer**: Small in-memory buffer for batching rapid commands

---

## 6. Context Gathering

### Information collected per command

```
FIELD                  SOURCE                          PRIVACY LEVEL
─────────────────────────────────────────────────────────────────────
command                User input (filtered)           Filtered
exit_code              $? / $status                    Safe
duration_ms            Calculated                       Safe
timestamp              date/EPOCHREALTIME              Safe
working_directory      $PWD                            Safe
shell_type             $SHELL / $0                     Safe
session_id             Generated at shell start        Safe
hostname               $HOSTNAME (optional)            Configurable
git_branch             git rev-parse (if in repo)      Safe
git_root               git rev-parse (if in repo)      Safe
git_dirty              git status --porcelain          Safe
terminal               $TERM                           Safe
```

### Git Context Gathering (Efficient)

```bash
# Only run git commands if in a git repo
# Cache results for short period to avoid repeated calls

_sw_git_context() {
    # Quick check if in git repo (fastest method)
    git rev-parse --is-inside-work-tree 2>/dev/null || return
    
    # Get info in single git call where possible
    git_root=$(git rev-parse --show-toplevel 2>/dev/null)
    git_branch=$(git symbolic-ref --short HEAD 2>/dev/null || 
                 git rev-parse --short HEAD 2>/dev/null)
    
    # Only check dirty status if needed (this is slower)
    # Could be made optional via config
    git_dirty=$(git status --porcelain 2>/dev/null | head -1)
}
```

---

## 7. Installation and Bootstrap

### Installer Script Design

The installer (`install.sh`) should:

1. **Detect environment**
   - OS type (Linux, macOS)
   - Available shells
   - Existing shell configs

2. **Download/build binary**
   - Prefer prebuilt binaries for common platforms
   - Fall back to cargo build if Rust toolchain present
   - Verify checksums

3. **Create directory structure**
   ```
   ~/.sw/
   ├── bin/
   │   └── sw              # Main binary
   ├── shell/
   │   ├── bash.sh         # Bash integration
   │   ├── zsh.sh          # Zsh integration
   │   └── fish.fish       # Fish integration
   ├── sw.db               # SQLite database
   ├── sw.sock             # Unix domain socket
   └── config.toml         # Configuration
   ```

4. **Configure shells (with user consent)**
   ```
   Detected shells: bash, zsh
   
   Would you like to configure sw for:
   [1] bash (~/.bashrc)
   [2] zsh (~/.zshrc)
   [3] All detected shells
   [4] None (manual setup)
   
   Choice: 
   ```

5. **Backup existing configs**
   ```
   Backing up ~/.bashrc to ~/.bashrc.sw-backup.20240115
   Adding sw integration to ~/.bashrc
   ```

6. **Start daemon**
   ```
   Starting sw daemon...
   sw is now learning from your shell usage.
   
   Commands:
     sw suggest    - View alias suggestions
     sw stats      - View usage statistics
     sw guard on   - Enable risky command warnings
     sw help       - Full documentation
   ```

### Safe Config Modification

```bash
# Approach for modifying shell configs safely

SW_MARKER_START="# >>> sw shell integration >>>"
SW_MARKER_END="# <<< sw shell integration <<<"

add_to_config() {
    config_file=$1
    integration_line=$2
    
    # Check if already configured
    if grep -q "$SW_MARKER_START" "$config_file" 2>/dev/null; then
        echo "sw already configured in $config_file"
        return 0
    fi
    
    # Backup
    cp "$config_file" "${config_file}.sw-backup.$(date +%Y%m%d%H%M%S)"
    
    # Append with markers
    cat >> "$config_file" << EOF

$SW_MARKER_START
$integration_line
$SW_MARKER_END
EOF
    
    echo "Added sw to $config_file"
}

remove_from_config() {
    config_file=$1
    
    # Remove lines between markers (inclusive)
    sed -i.bak "/$SW_MARKER_START/,/$SW_MARKER_END/d" "$config_file"
}
```

### Uninstall Process

```bash
sw uninstall

# 1. Stop daemon
# 2. Remove shell integration from configs
# 3. Optionally export data before deletion
# 4. Remove ~/.sw directory
# 5. Provide manual cleanup instructions if needed
```

---

## 8. Performance Benchmarks (Targets)

| Operation | Target | Method |
|-----------|--------|--------|
| Shell hook overhead | < 5ms | Direct socket write |
| Guard check (sync) | < 50ms | Cached patterns |
| Command logging | < 2ms | Async fire-and-forget |
| Git context gathering | < 20ms | Cached, only if in repo |
| Total prompt delay | < 10ms | Aggregate target |

### Measurement

```bash
# Benchmark prompt delay
time for i in {1..100}; do true; done

# Before sw: ~0.001s per iteration
# After sw:  ~0.005s per iteration (target)
```
