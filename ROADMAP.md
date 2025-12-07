# sw Roadmap and MVP Definition

## MVP v0.1 - Core Functionality (3-4 weeks)

### Strict MVP Scope

**Week 1-2: Foundation**
- [ ] Daemon that runs in background
- [ ] SQLite database initialization with core schema
- [ ] Unix domain socket server for IPC
- [ ] Basic CLI scaffolding (`sw` command)
- [ ] Bash shell integration (single shell first)
- [ ] Command logging with privacy filtering

**Week 3: Intelligence**
- [ ] Command normalization and template extraction
- [ ] Basic alias candidate detection (frequency-based)
- [ ] `sw suggest` command with top 5 suggestions

**Week 4: Polish**
- [ ] Installation script
- [ ] `sw stats` with basic metrics
- [ ] Documentation and README
- [ ] Basic test suite

### MVP Feature Matrix

| Feature | v0.1 MVP | Deferred |
|---------|----------|----------|
| Command logging | ✅ | - |
| Privacy filtering | ✅ Basic patterns | ML-based detection |
| Alias suggestions | ✅ Frequency-based | Semantic similarity |
| Typo detection | ❌ | v0.2 |
| Guard mode | ❌ | v0.2 |
| Bash support | ✅ | - |
| Zsh support | ❌ | v0.2 |
| Fish support | ❌ | v0.3 |
| Statistics | ✅ Basic | Visualizations |
| Project awareness | ❌ | v0.3 |
| Time saved metrics | ❌ | v0.3 |
| Auto-apply aliases | ❌ | v0.3 |

### What is explicitly DEFERRED

1. **Machine Learning**: No ML models, embeddings, or neural networks
2. **Fancy UI**: No TUI library, no colors beyond basic ANSI
3. **Multi-user support**: Single user only
4. **Cloud sync**: No network calls whatsoever
5. **Plugin system**: No extensibility API
6. **Auto-completion integration**: Manual suggestions only
7. **Windows support**: Unix-like systems only

---

## Three-Phase Roadmap

### Phase 1: Logging + Basic Alias Suggestions (v0.1)
**Duration**: 4 weeks
**Goal**: Prove the concept, start collecting data

```
DELIVERABLES:
├── sw daemon (background service)
├── sw log (internal, called by shell hooks)
├── sw suggest (show alias recommendations)
├── sw stats (basic usage counts)
├── sw status (daemon health)
├── Bash integration
└── Installation script

USER STORY:
"As a developer, I can install sw with one command, and after a week
of usage, see suggestions for aliases that would save me typing."

SUCCESS METRICS:
- < 10ms shell overhead
- Correctly identifies top 5 frequently-used long commands
- Zero crashes in daemon over 7 days
- Works on Ubuntu 22.04, macOS 13+
```

### Phase 2: Typo Correction + Guard Mode (v0.2)
**Duration**: 3 weeks
**Goal**: Add protective features

```
DELIVERABLES:
├── Typo pattern detection
├── sw fix (suggest correction for last failed command)
├── Guard mode for risky commands
├── sw guard on/off
├── Zsh integration
└── Configuration file support

USER STORY:
"When I make a typo and the command fails, sw can suggest what I
probably meant. When I'm about to run a destructive command, sw
warns me first."

SUCCESS METRICS:
- Detects >80% of common typos within session
- < 50ms guard check latency
- Zero false positives for critical risk commands
- Configurable risk thresholds
```

### Phase 3: Project Awareness + Visualization (v0.3)
**Duration**: 4 weeks
**Goal**: Context-aware intelligence

```
DELIVERABLES:
├── Project/repo detection and tracking
├── Per-project suggestions
├── sw stats --project (project-specific stats)
├── Time saved metrics
├── Fish integration
├── Simple ASCII visualizations
└── Export/import functionality

USER STORY:
"sw understands that I use different commands in different projects.
It shows me how much time I've saved and gives project-specific
suggestions."

SUCCESS METRICS:
- Correctly identifies project boundaries
- Separate suggestions per project
- Accurate time-saved calculations
- Full shell support (bash/zsh/fish)
```

---

## Feature Details by Phase

### Phase 1 Features

#### F1.1: Command Logging
```
INPUT:  Shell hook sends command data
OUTPUT: Row inserted in commands table

Data collected:
- raw_command (after privacy filter)
- normalized_command (template)
- working_directory
- timestamp
- exit_code (when available)
- session_id
```

#### F1.2: Privacy Filtering
```
Patterns filtered:
- password=*, token=*, api_key=*
- Inline environment variables
- Common secret formats (AWS keys, GitHub tokens)
- User-defined patterns from config
```

#### F1.3: Alias Suggestions
```
Algorithm: Frequency-based
Threshold: >= 5 uses, >= 15 characters
Output: 
  Your most-used commands:
  
  1. git commit -m "..."     (used 47 times)
     → Suggested alias: gcm='git commit -m'
     
  2. cmake -B build -DCMAKE_BUILD_TYPE=Debug  (used 23 times)
     → Suggested alias: cmbd='cmake -B build -DCMAKE_BUILD_TYPE=Debug'
```

#### F1.4: Basic Statistics
```
$ sw stats

Commands logged:     1,234
Unique commands:       456
Sessions:               23
Active days:            14

Top commands:
  git status          (89)
  git diff            (67)
  make -j8            (45)
  
Top directories:
  ~/projects/myapp    (567)
  ~/projects/lib      (234)
```

### Phase 2 Features

#### F2.1: Typo Detection
```
Algorithm: Levenshtein distance on sequential failed→successful

$ gti status
bash: gti: command not found
$ git status
# sw detects this pattern

$ sw fix
Did you mean: git status
(Pattern: gti → git detected 3 times)
```

#### F2.2: Guard Mode
```
$ sw guard on
Guard mode enabled. Risky commands will require confirmation.

$ rm -rf ./build/*
⚠ sw: Risky command detected (level 2/4)
  Recursive delete with wildcard
  
  [y] Execute  [n] Cancel  [?] Details
> y
Executing...
```

#### F2.3: Configuration
```toml
# ~/.sw/config.toml

[general]
shell = "auto"  # auto, bash, zsh, fish

[privacy]
redact_patterns = [
    "MY_SECRET_.*",
]

[guard]
enabled = true
min_risk_level = 2  # Warn on level 2+

[suggestions]
min_frequency = 5
min_length = 15
```

### Phase 3 Features

#### F3.1: Project Awareness
```
Detection:
- Look for .git directory
- Look for project markers (Cargo.toml, CMakeLists.txt, package.json)
- Track per-project statistics

$ sw stats --project
Project: myapp (/home/user/projects/myapp)
Type: C++ (detected via CMakeLists.txt)

Commands: 456
Build commands: 123
Test commands: 45
Git commands: 234

Suggestions for this project:
  cmake --build build --target test  →  cmbt
```

#### F3.2: Time Saved Metrics
```
Calculation:
- Track aliases applied
- Calculate keystrokes saved
- Estimate time at 5 chars/second

$ sw stats --saved

Time Saved Report (last 30 days)
────────────────────────────────
Aliases used:           234 times
Keystrokes saved:     5,670
Estimated time saved:    ~19 minutes

Typos caught:            12
Risky commands warned:    3

Top time-saving aliases:
  gcm  (git commit -m)     - saved 8 min
  gp   (git push)          - saved 4 min
```

#### F3.3: Visualization
```
$ sw stats --chart

Command frequency (last 7 days):
Mon ████████████████████████████████ 156
Tue ████████████████████████ 89
Wed ██████████████████████████████ 134
Thu ████████████████████ 78
Fri ██████████████████████████████████████ 189
Sat ████████ 34
Sun ██████ 23

Hourly activity:
    6  7  8  9 10 11 12 13 14 15 16 17 18 19 20 21 22
    ▁  ▂  ▅  █  █  ▇  ▃  ▂  ▅  █  █  █  ▇  ▅  ▃  ▂  ▁
```

---

## Technical Milestones

### Week 1
- [x] Project structure setup
- [ ] CMake build system
- [ ] SQLite wrapper class
- [ ] Database schema initialization
- [ ] Basic daemon skeleton (fork, socket)

### Week 2
- [ ] Socket server (accept, read, write)
- [ ] Message protocol (JSON or MessagePack)
- [ ] CLI argument parsing
- [ ] `sw status` command
- [ ] Bash hook script

### Week 3
- [ ] Command logging flow (hook → daemon → DB)
- [ ] Privacy filter implementation
- [ ] Template extraction
- [ ] Basic alias detection query
- [ ] `sw suggest` command

### Week 4
- [ ] Installation script
- [ ] `sw stats` command
- [ ] Unit tests for core logic
- [ ] Integration test for full flow
- [ ] README and documentation
- [ ] Bug fixes and polish

---

## Risk Mitigation

| Risk | Mitigation |
|------|------------|
| Shell overhead too high | Profile early, use async logging from day 1 |
| Database grows too large | Implement retention policy, archive old data |
| Privacy leaks | Extensive testing of filter, conservative defaults |
| Daemon crashes | Watchdog process, graceful restart, no data loss |
| Cross-platform issues | Focus on Linux first, test on macOS weekly |

---

## Definition of Done (v0.1)

- [ ] Single command installs sw on Ubuntu 22.04
- [ ] Daemon starts automatically and survives logout
- [ ] Commands logged with < 10ms overhead
- [ ] `sw suggest` shows meaningful suggestions after 100+ commands
- [ ] `sw stats` shows accurate counts
- [ ] No secrets logged (verified by audit)
- [ ] README with installation and usage instructions
- [ ] 80%+ code coverage on core logic
- [ ] Passes CI on every commit
