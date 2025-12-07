# sw - Privacy-First Terminal Workflow Assistant

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              User's Terminal                                 │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                    Shell (bash/zsh/fish)                             │   │
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────────────┐  │   │
│  │  │  preexec    │  │  precmd     │  │  Guard Mode Interceptor     │  │   │
│  │  │  hook       │  │  hook       │  │  (optional)                 │  │   │
│  │  └──────┬──────┘  └──────┬──────┘  └──────────────┬──────────────┘  │   │
│  └─────────┼────────────────┼────────────────────────┼──────────────────┘   │
│            │                │                        │                       │
│            v                v                        v                       │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                     Unix Domain Socket                               │   │
│  │                   (~/.sw/sw.sock)                                    │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│            │                │                        │                       │
└────────────┼────────────────┼────────────────────────┼───────────────────────┘
             │                │                        │
             v                v                        v
┌─────────────────────────────────────────────────────────────────────────────┐
│                           sw-daemon (C++)                                    │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────────────────┐  │
│  │  Command Logger │  │  Pattern        │  │  Risk Analyzer              │  │
│  │  Service        │  │  Analyzer       │  │  Service                    │  │
│  └────────┬────────┘  └────────┬────────┘  └──────────────┬──────────────┘  │
│           │                    │                          │                  │
│           v                    v                          v                  │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                      SQLite Database                                 │   │
│  │                   (~/.sw/sw.db)                                      │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                                                             │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                    Background Analysis Engine                        │   │
│  │  - Alias candidate detection                                         │   │
│  │  - Typo pattern matching                                             │   │
│  │  - Command template extraction                                       │   │
│  │  - Statistics aggregation                                            │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────────────────┘
             │
             v
┌─────────────────────────────────────────────────────────────────────────────┐
│                              sw CLI                                          │
│  ┌───────────┐  ┌───────────┐  ┌───────────┐  ┌───────────┐  ┌───────────┐ │
│  │ sw suggest│  │ sw stats  │  │ sw guard  │  │ sw config │  │ sw export │ │
│  └───────────┘  └───────────┘  └───────────┘  └───────────┘  └───────────┘ │
└─────────────────────────────────────────────────────────────────────────────┘
```

## Component Communication

### 1. Shell → Daemon Communication
- **Protocol**: Unix Domain Socket with MessagePack serialization
- **Location**: `~/.sw/sw.sock`
- **Latency target**: < 5ms for logging, < 50ms for guard checks
- **Non-blocking**: Shell hooks use async fire-and-forget for logging

### 2. Message Types

```
┌────────────────────┬────────────────────────────────────────────────────────┐
│ Message Type       │ Description                                            │
├────────────────────┼────────────────────────────────────────────────────────┤
│ CMD_LOG            │ Log a command execution (fire-and-forget)              │
│ CMD_PRE_CHECK      │ Check command before execution (sync, for guard mode)  │
│ QUERY_SUGGESTIONS  │ Request suggestions for current context                │
│ QUERY_STATS        │ Request statistics                                     │
│ CONFIG_UPDATE      │ Update configuration                                   │
└────────────────────┴────────────────────────────────────────────────────────┘
```

### 3. Latency Optimization Strategy

1. **Async Logging**: Shell hooks send log messages without waiting for response
2. **Write Batching**: Daemon batches SQLite writes every 100ms or 50 commands
3. **Memory Cache**: Hot data (recent commands, patterns) cached in memory
4. **Background Analysis**: Pattern detection runs in separate thread during idle
5. **Connection Pooling**: Keep socket connection alive between commands

## Privacy Architecture

### Data Flow with Privacy Filters

```
Command Input
      │
      v
┌─────────────────────────────────────────┐
│         Privacy Filter Layer            │
│  - Strip environment variable values    │
│  - Redact tokens/keys/passwords         │
│  - Hash sensitive arguments             │
│  - Configurable redaction patterns      │
└─────────────────────────────────────────┘
      │
      v
┌─────────────────────────────────────────┐
│         Command Normalizer              │
│  - Extract command template             │
│  - Parameterize paths/arguments         │
│  - Identify command category            │
└─────────────────────────────────────────┘
      │
      v
   SQLite DB
```

### What is NEVER stored:
- Environment variable values
- API keys, tokens, passwords
- Command output/stdout/stderr
- File contents
- SSH keys or credentials

### Configurable Redaction Patterns:
```
# ~/.sw/config.toml
[privacy]
redact_patterns = [
    "password=.*",
    "token=.*", 
    "apikey=.*",
    "AWS_.*=.*",
    "--password \\S+",
]
sensitive_env_vars = ["AWS_SECRET", "GITHUB_TOKEN", "DATABASE_URL"]
```

## Daemon Architecture (C++)

### Core Components

```cpp
// Main daemon structure
namespace sw {

class Daemon {
    // Core services
    std::unique_ptr<SocketServer> socket_server_;
    std::unique_ptr<Database> database_;
    std::unique_ptr<CommandLogger> logger_;
    std::unique_ptr<PatternAnalyzer> analyzer_;
    std::unique_ptr<RiskAnalyzer> risk_analyzer_;
    std::unique_ptr<SuggestionEngine> suggestions_;
    
    // Background workers
    std::unique_ptr<ThreadPool> worker_pool_;
    std::unique_ptr<AnalysisScheduler> scheduler_;
    
    // Memory caches
    LRUCache<std::string, CommandPattern> pattern_cache_;
    LRUCache<std::string, RiskAssessment> risk_cache_;
};

}
```

### Thread Model

```
┌─────────────────────────────────────────────────────────────────┐
│                        Main Thread                               │
│  - Socket accept loop                                           │
│  - Signal handling                                              │
│  - Graceful shutdown coordination                               │
└─────────────────────────────────────────────────────────────────┘
        │
        v
┌─────────────────────────────────────────────────────────────────┐
│                    I/O Thread Pool (2-4 threads)                │
│  - Handle incoming socket messages                              │
│  - Quick queries and responses                                  │
│  - Async logging                                                │
└─────────────────────────────────────────────────────────────────┘
        │
        v
┌─────────────────────────────────────────────────────────────────┐
│                  Analysis Thread (1 thread)                      │
│  - Pattern detection                                            │
│  - Typo analysis                                                │
│  - Statistics aggregation                                       │
│  - Runs during idle periods                                     │
└─────────────────────────────────────────────────────────────────┘
        │
        v
┌─────────────────────────────────────────────────────────────────┐
│                  Database Thread (1 thread)                      │
│  - Batched writes                                               │
│  - Query execution                                              │
│  - Periodic vacuum/optimization                                 │
└─────────────────────────────────────────────────────────────────┘
```
