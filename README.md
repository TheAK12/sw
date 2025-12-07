# sw

Privacy-first terminal workflow assistant that learns from your shell usage.

## Features

- **Alias Suggestions**: Detects frequently-used long commands and suggests shorter aliases
- **Typo Correction**: Learns your common typos and suggests corrections
- **Guard Mode**: Warns before executing risky commands (rm -rf, force push, etc.)
- **Privacy-First**: All data stays local. No network calls. Sensitive data is automatically redacted.
- **C++ Focused**: Optimized for C++ development workflows (cmake, make, git)

## Quick Start

```bash
# Install
curl -fsSL https://sw.dev/install.sh | bash

# Restart your shell, then check status
sw status

# After some usage, view suggestions
sw suggest

# Enable guard mode
sw_guard_on
```

## Commands

| Command | Description |
|---------|-------------|
| `sw suggest` | Show alias suggestions based on your usage |
| `sw stats` | Show command statistics |
| `sw status` | Show daemon status |
| `sw guard on` | Enable risky command warnings |
| `sw guard off` | Disable risky command warnings |
| `sw config` | View/edit configuration |

## How It Works

```
┌──────────────────────────────────────────────────────────────────┐
│                         Your Terminal                            │
│                                                                  │
│  $ cmake -B build -DCMAKE_BUILD_TYPE=Debug                      │
│  $ cmake --build build                                           │
│  $ ./build/bin/tests                                             │
│                     │                                            │
└─────────────────────┼────────────────────────────────────────────┘
                      │
                      v
┌──────────────────────────────────────────────────────────────────┐
│                      sw Daemon                                   │
│                                                                  │
│  [Privacy Filter] → [Pattern Analyzer] → [SQLite DB]            │
│                                                                  │
└──────────────────────────────────────────────────────────────────┘
                      │
                      v
┌──────────────────────────────────────────────────────────────────┐
│  $ sw suggest                                                    │
│                                                                  │
│  Suggested aliases:                                              │
│                                                                  │
│  1. cmake -B build -DCMAKE_BUILD_TYPE=Debug   (23 uses)         │
│     → cmbd='cmake -B build -DCMAKE_BUILD_TYPE=Debug'            │
│                                                                  │
│  2. cmake --build build                        (45 uses)         │
│     → cmb='cmake --build build'                                  │
│                                                                  │
└──────────────────────────────────────────────────────────────────┘
```

## Privacy

sw takes privacy seriously:

- **No network calls**: Everything runs locally
- **No secrets logged**: Passwords, API keys, tokens are automatically redacted
- **No output captured**: Only the command itself is logged, never stdout/stderr
- **Configurable retention**: Data older than 90 days is automatically deleted
- **Your data, your control**: Export or delete your data anytime

### What's Redacted

```bash
# These are automatically sanitized:
$ export API_KEY=secret123        # → export API_KEY=[REDACTED]
$ curl -H "Authorization: Bearer xyz"  # → curl -H "Authorization: [REDACTED]"
$ mysql -p mypassword             # → mysql -p [REDACTED]
```

## Configuration

Configuration file: `~/.sw/config.toml`

```toml
[general]
shell = "auto"           # auto, bash, zsh, fish
retention_days = 90      # How long to keep command history

[privacy]
redact_patterns = [
    "MY_SECRET_.*",      # Custom patterns to redact
]

[guard]
enabled = true
min_risk_level = 2       # 1=low, 2=medium, 3=high, 4=critical

[suggestions]
min_frequency = 5        # Minimum uses before suggesting alias
min_length = 15          # Minimum command length to consider
```

## Shell Support

| Shell | Status | Integration |
|-------|--------|-------------|
| Bash | Supported | DEBUG trap + PROMPT_COMMAND |
| Zsh | Supported | preexec/precmd hooks |
| Fish | Supported | fish_preexec/fish_postexec events |

## Guard Mode

Guard mode warns you before executing potentially dangerous commands:

```
$ rm -rf ./build/*

  sw: Risky command detected (level 2/4)

  Reasons:
    - Recursive force delete with wildcard

  Safer alternative:
    - rm -ri ./build/*  (interactive mode)

  [y] Execute  [n] Cancel  [a] Use alternative
```

### Risk Levels

| Level | Name | Examples |
|-------|------|----------|
| 1 | Low | `rm file.txt` |
| 2 | Medium | `rm -rf dir/`, `git reset --hard` |
| 3 | High | `git push -f`, `DROP TABLE` |
| 4 | Critical | `rm -rf /`, `dd of=/dev/sda` |

## Building from Source

```bash
# Requirements: CMake 3.16+, C++20 compiler, SQLite3

git clone https://github.com/your-org/sw.git
cd sw
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j$(nproc)

# Install
sudo cmake --install build
```

## Project Structure

```
sw/
├── include/sw/          # Public headers
│   ├── types.hpp        # Core type definitions
│   ├── database.hpp     # SQLite wrapper
│   ├── privacy_filter.hpp
│   ├── command_parser.hpp
│   ├── pattern_analyzer.hpp
│   └── risk_analyzer.hpp
├── src/
│   ├── core/            # Core library
│   ├── daemon/          # Background daemon
│   ├── cli/             # CLI commands
│   └── utils/           # Utilities
├── shell/               # Shell integrations
├── tests/               # Test suite
├── schema.sql           # Database schema
└── CMakeLists.txt
```

## Contributing

Contributions welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) first.

### Development Setup

```bash
# Clone
git clone https://github.com/your-org/sw.git
cd sw

# Build with debug flags
cmake -B build -DCMAKE_BUILD_TYPE=Debug -DSW_BUILD_TESTS=ON
cmake --build build

# Run tests
ctest --test-dir build --output-on-failure
```

## License

MIT License - see [LICENSE](LICENSE) for details.

## Acknowledgments

- Inspired by tools like `thefuck`, `zsh-autosuggestions`, and `atuin`
- Built with SQLite for reliable local storage
- Shell integration patterns from various open-source projects
