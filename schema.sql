-- sw Database Schema
-- Version: 1.0
-- Privacy-first terminal workflow assistant

-- Enable foreign keys and WAL mode for performance
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;
PRAGMA synchronous = NORMAL;

-- ============================================================================
-- CORE TABLES
-- ============================================================================

-- Sessions represent terminal sessions
CREATE TABLE IF NOT EXISTS sessions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    session_id TEXT UNIQUE NOT NULL,           -- UUID for the session
    shell_type TEXT NOT NULL,                   -- bash, zsh, fish
    started_at INTEGER NOT NULL,                -- Unix timestamp
    ended_at INTEGER,                           -- NULL if still active
    working_directory TEXT,                     -- Initial working directory
    hostname TEXT,                              -- Machine hostname
    
    CONSTRAINT valid_shell CHECK (shell_type IN ('bash', 'zsh', 'fish', 'unknown'))
);

CREATE INDEX idx_sessions_started_at ON sessions(started_at);
CREATE INDEX idx_sessions_active ON sessions(ended_at) WHERE ended_at IS NULL;

-- Projects represent git repositories or project directories
CREATE TABLE IF NOT EXISTS projects (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    path TEXT UNIQUE NOT NULL,                  -- Canonical path to project root
    name TEXT NOT NULL,                         -- Project name (directory name or git remote name)
    git_remote_url TEXT,                        -- Sanitized git remote URL (no credentials)
    detected_type TEXT,                         -- cpp, rust, python, node, etc.
    first_seen_at INTEGER NOT NULL,
    last_accessed_at INTEGER NOT NULL,
    total_commands INTEGER DEFAULT 0,
    
    CONSTRAINT valid_project_type CHECK (
        detected_type IN ('cpp', 'rust', 'python', 'node', 'go', 'java', 'ruby', 'mixed', 'unknown', NULL)
    )
);

CREATE INDEX idx_projects_last_accessed ON projects(last_accessed_at DESC);
CREATE INDEX idx_projects_type ON projects(detected_type);

-- Commands table - the core command history
CREATE TABLE IF NOT EXISTS commands (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    
    -- Command data
    raw_command TEXT NOT NULL,                  -- Original command (after privacy filtering)
    normalized_command TEXT NOT NULL,           -- Parameterized version for pattern matching
    command_hash TEXT NOT NULL,                 -- Hash for quick lookup
    
    -- Execution context
    session_id INTEGER REFERENCES sessions(id),
    project_id INTEGER REFERENCES projects(id),
    working_directory TEXT NOT NULL,
    
    -- Execution metadata
    executed_at INTEGER NOT NULL,               -- Unix timestamp (milliseconds)
    duration_ms INTEGER,                        -- Execution time if available
    exit_code INTEGER,                          -- NULL if unknown
    
    -- Classification
    command_type TEXT NOT NULL,                 -- build, test, git, file, network, etc.
    risk_level INTEGER DEFAULT 0,               -- 0=safe, 1=low, 2=medium, 3=high, 4=critical
    
    -- Analysis flags
    is_alias_candidate BOOLEAN DEFAULT FALSE,
    is_typo_source BOOLEAN DEFAULT FALSE,
    is_typo_correction BOOLEAN DEFAULT FALSE,
    typo_corrects_id INTEGER REFERENCES commands(id),
    
    -- Sequence tracking for typo detection
    sequence_in_session INTEGER,                -- Order within session
    
    CONSTRAINT valid_command_type CHECK (
        command_type IN ('build', 'test', 'run', 'git', 'file', 'network', 'db', 'system', 'editor', 'other')
    ),
    CONSTRAINT valid_risk_level CHECK (risk_level BETWEEN 0 AND 4)
);

CREATE INDEX idx_commands_executed_at ON commands(executed_at DESC);
CREATE INDEX idx_commands_hash ON commands(command_hash);
CREATE INDEX idx_commands_normalized ON commands(normalized_command);
CREATE INDEX idx_commands_session ON commands(session_id);
CREATE INDEX idx_commands_project ON commands(project_id);
CREATE INDEX idx_commands_exit_code ON commands(exit_code);
CREATE INDEX idx_commands_type ON commands(command_type);
CREATE INDEX idx_commands_alias_candidate ON commands(is_alias_candidate) WHERE is_alias_candidate = TRUE;

-- ============================================================================
-- PATTERN TABLES
-- ============================================================================

-- Command templates represent parameterized command patterns
CREATE TABLE IF NOT EXISTS command_templates (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    template TEXT UNIQUE NOT NULL,              -- e.g., "git commit -m {MSG}"
    base_command TEXT NOT NULL,                 -- e.g., "git"
    command_type TEXT NOT NULL,
    
    -- Statistics
    total_uses INTEGER DEFAULT 0,
    successful_uses INTEGER DEFAULT 0,
    failed_uses INTEGER DEFAULT 0,
    
    -- Timing
    first_seen_at INTEGER NOT NULL,
    last_seen_at INTEGER NOT NULL,
    avg_duration_ms REAL,
    
    -- Analysis results
    suggested_alias TEXT,                       -- Auto-generated alias suggestion
    alias_potential_score REAL DEFAULT 0,       -- 0-1 score for alias worthiness
    
    CONSTRAINT valid_template_type CHECK (
        command_type IN ('build', 'test', 'run', 'git', 'file', 'network', 'db', 'system', 'editor', 'other')
    )
);

CREATE INDEX idx_templates_alias_score ON command_templates(alias_potential_score DESC);
CREATE INDEX idx_templates_uses ON command_templates(total_uses DESC);
CREATE INDEX idx_templates_base_cmd ON command_templates(base_command);

-- Link commands to templates
CREATE TABLE IF NOT EXISTS command_template_instances (
    command_id INTEGER PRIMARY KEY REFERENCES commands(id) ON DELETE CASCADE,
    template_id INTEGER REFERENCES command_templates(id) ON DELETE CASCADE,
    extracted_params TEXT                       -- JSON of extracted parameters
);

CREATE INDEX idx_template_instances_template ON command_template_instances(template_id);

-- Alias suggestions generated by the system
CREATE TABLE IF NOT EXISTS alias_suggestions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    template_id INTEGER REFERENCES command_templates(id),
    
    original_command TEXT NOT NULL,             -- Full command or template
    suggested_alias TEXT NOT NULL,              -- Suggested short name
    expansion TEXT NOT NULL,                    -- What the alias expands to
    
    -- Scoring
    frequency_score REAL NOT NULL,              -- Based on usage count
    length_savings_score REAL NOT NULL,         -- Characters saved
    overall_score REAL NOT NULL,                -- Combined score
    
    -- Status
    status TEXT DEFAULT 'pending',              -- pending, accepted, rejected, applied
    created_at INTEGER NOT NULL,
    reviewed_at INTEGER,
    
    -- Usage tracking after acceptance
    times_used INTEGER DEFAULT 0,
    estimated_time_saved_ms INTEGER DEFAULT 0,
    
    CONSTRAINT valid_alias_status CHECK (status IN ('pending', 'accepted', 'rejected', 'applied'))
);

CREATE INDEX idx_alias_suggestions_score ON alias_suggestions(overall_score DESC);
CREATE INDEX idx_alias_suggestions_status ON alias_suggestions(status);

-- ============================================================================
-- TYPO DETECTION TABLES
-- ============================================================================

-- Typo patterns detected by the system
CREATE TABLE IF NOT EXISTS typo_patterns (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    
    typo_command TEXT NOT NULL,                 -- The mistyped command
    correction_command TEXT NOT NULL,           -- The corrected version
    
    -- Edit distance analysis
    levenshtein_distance INTEGER NOT NULL,
    similarity_score REAL NOT NULL,             -- 0-1, higher = more similar
    
    -- Statistics
    occurrence_count INTEGER DEFAULT 1,
    first_seen_at INTEGER NOT NULL,
    last_seen_at INTEGER NOT NULL,
    
    -- Confidence
    confidence_score REAL DEFAULT 0,            -- Based on occurrence count and pattern
    
    UNIQUE(typo_command, correction_command)
);

CREATE INDEX idx_typo_patterns_typo ON typo_patterns(typo_command);
CREATE INDEX idx_typo_patterns_confidence ON typo_patterns(confidence_score DESC);

-- Failed commands that might be typos (for analysis)
CREATE TABLE IF NOT EXISTS failed_commands (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    command_id INTEGER REFERENCES commands(id) ON DELETE CASCADE,
    raw_command TEXT NOT NULL,
    error_type TEXT,                            -- command_not_found, syntax_error, etc.
    next_successful_command_id INTEGER REFERENCES commands(id),
    time_to_correction_ms INTEGER,              -- Time between failure and correction
    analyzed BOOLEAN DEFAULT FALSE
);

CREATE INDEX idx_failed_commands_analyzed ON failed_commands(analyzed) WHERE analyzed = FALSE;

-- ============================================================================
-- RISK ANALYSIS TABLES  
-- ============================================================================

-- Risky command patterns
CREATE TABLE IF NOT EXISTS risky_patterns (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    pattern TEXT UNIQUE NOT NULL,               -- Regex pattern
    risk_level INTEGER NOT NULL,                -- 1-4
    category TEXT NOT NULL,                     -- destructive, data_loss, security, network
    description TEXT NOT NULL,
    safer_alternative TEXT,                     -- Suggested safer command
    requires_confirmation BOOLEAN DEFAULT TRUE,
    
    -- Built-in vs user-defined
    is_builtin BOOLEAN DEFAULT TRUE,
    created_at INTEGER NOT NULL,
    
    CONSTRAINT valid_risky_level CHECK (risk_level BETWEEN 1 AND 4),
    CONSTRAINT valid_risky_category CHECK (
        category IN ('destructive', 'data_loss', 'security', 'network', 'performance')
    )
);

-- Audit log for risky command executions
CREATE TABLE IF NOT EXISTS risky_command_log (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    command_id INTEGER REFERENCES commands(id),
    pattern_id INTEGER REFERENCES risky_patterns(id),
    
    -- What happened
    action_taken TEXT NOT NULL,                 -- executed, cancelled, modified
    user_confirmed BOOLEAN,
    
    executed_at INTEGER NOT NULL,
    
    CONSTRAINT valid_action CHECK (action_taken IN ('executed', 'cancelled', 'modified'))
);

CREATE INDEX idx_risky_log_pattern ON risky_command_log(pattern_id);
CREATE INDEX idx_risky_log_action ON risky_command_log(action_taken);

-- ============================================================================
-- AGGREGATION TABLES (for fast statistics)
-- ============================================================================

-- Daily command statistics
CREATE TABLE IF NOT EXISTS daily_stats (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    date TEXT NOT NULL,                         -- YYYY-MM-DD
    project_id INTEGER REFERENCES projects(id),
    
    total_commands INTEGER DEFAULT 0,
    successful_commands INTEGER DEFAULT 0,
    failed_commands INTEGER DEFAULT 0,
    
    -- By type
    build_commands INTEGER DEFAULT 0,
    test_commands INTEGER DEFAULT 0,
    git_commands INTEGER DEFAULT 0,
    
    -- Typos and risk
    typo_count INTEGER DEFAULT 0,
    risky_commands_executed INTEGER DEFAULT 0,
    risky_commands_cancelled INTEGER DEFAULT 0,
    
    -- Time saved metrics
    estimated_keystrokes_saved INTEGER DEFAULT 0,
    estimated_time_saved_ms INTEGER DEFAULT 0,
    
    UNIQUE(date, project_id)
);

CREATE INDEX idx_daily_stats_date ON daily_stats(date DESC);
CREATE INDEX idx_daily_stats_project ON daily_stats(project_id);

-- Hourly activity patterns (for time-based suggestions)
CREATE TABLE IF NOT EXISTS hourly_patterns (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    hour INTEGER NOT NULL,                      -- 0-23
    day_of_week INTEGER NOT NULL,               -- 0=Sunday, 6=Saturday
    project_id INTEGER REFERENCES projects(id),
    
    avg_commands REAL DEFAULT 0,
    most_common_type TEXT,
    
    UNIQUE(hour, day_of_week, project_id),
    CONSTRAINT valid_hour CHECK (hour BETWEEN 0 AND 23),
    CONSTRAINT valid_dow CHECK (day_of_week BETWEEN 0 AND 6)
);

-- ============================================================================
-- CONFIGURATION TABLES
-- ============================================================================

-- Key-value configuration store
CREATE TABLE IF NOT EXISTS config (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL,
    updated_at INTEGER NOT NULL
);

-- User-defined aliases (separate from suggestions)
CREATE TABLE IF NOT EXISTS user_aliases (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT UNIQUE NOT NULL,
    expansion TEXT NOT NULL,
    source TEXT DEFAULT 'user',                 -- user, sw_suggestion
    times_used INTEGER DEFAULT 0,
    created_at INTEGER NOT NULL
);

-- ============================================================================
-- VIEWS
-- ============================================================================

-- Top alias candidates
CREATE VIEW IF NOT EXISTS v_top_alias_candidates AS
SELECT 
    ct.template,
    ct.total_uses,
    ct.alias_potential_score,
    ct.suggested_alias,
    LENGTH(ct.template) as command_length,
    (ct.total_uses * LENGTH(ct.template) * ct.alias_potential_score) as priority_score
FROM command_templates ct
WHERE ct.total_uses >= 5
  AND LENGTH(ct.template) >= 15
  AND ct.alias_potential_score > 0.3
ORDER BY priority_score DESC
LIMIT 20;

-- Recent typo patterns
CREATE VIEW IF NOT EXISTS v_recent_typos AS
SELECT 
    tp.typo_command,
    tp.correction_command,
    tp.occurrence_count,
    tp.confidence_score,
    tp.last_seen_at
FROM typo_patterns tp
WHERE tp.occurrence_count >= 2
  AND tp.confidence_score > 0.5
ORDER BY tp.last_seen_at DESC
LIMIT 50;

-- Project activity summary
CREATE VIEW IF NOT EXISTS v_project_summary AS
SELECT 
    p.id,
    p.name,
    p.path,
    p.detected_type,
    p.total_commands,
    p.last_accessed_at,
    (SELECT COUNT(*) FROM commands c WHERE c.project_id = p.id AND c.exit_code = 0) as successful_commands,
    (SELECT COUNT(*) FROM commands c WHERE c.project_id = p.id AND c.exit_code != 0) as failed_commands
FROM projects p
ORDER BY p.last_accessed_at DESC;

-- ============================================================================
-- TRIGGERS
-- ============================================================================

-- Update project command count
CREATE TRIGGER IF NOT EXISTS tr_update_project_commands
AFTER INSERT ON commands
WHEN NEW.project_id IS NOT NULL
BEGIN
    UPDATE projects 
    SET total_commands = total_commands + 1,
        last_accessed_at = NEW.executed_at
    WHERE id = NEW.project_id;
END;

-- Update template statistics
CREATE TRIGGER IF NOT EXISTS tr_update_template_stats
AFTER INSERT ON command_template_instances
BEGIN
    UPDATE command_templates
    SET total_uses = total_uses + 1,
        last_seen_at = (SELECT executed_at FROM commands WHERE id = NEW.command_id),
        successful_uses = successful_uses + 
            CASE WHEN (SELECT exit_code FROM commands WHERE id = NEW.command_id) = 0 THEN 1 ELSE 0 END,
        failed_uses = failed_uses + 
            CASE WHEN (SELECT exit_code FROM commands WHERE id = NEW.command_id) != 0 THEN 1 ELSE 0 END
    WHERE id = NEW.template_id;
END;

-- ============================================================================
-- SEED DATA: Built-in risky patterns
-- ============================================================================

INSERT OR IGNORE INTO risky_patterns (pattern, risk_level, category, description, safer_alternative, is_builtin, created_at) VALUES
-- Destructive file operations
('rm\s+-rf\s+/', 4, 'destructive', 'Recursive force delete from root', 'Use trash-cli or specify exact path', TRUE, strftime('%s', 'now')),
('rm\s+-rf\s+\*', 4, 'destructive', 'Recursive force delete with wildcard', 'List files first with ls, then delete specific items', TRUE, strftime('%s', 'now')),
('rm\s+-rf\s+~', 4, 'destructive', 'Recursive force delete home directory', 'Specify exact subdirectory', TRUE, strftime('%s', 'now')),
('rm\s+-rf\s+\.', 3, 'destructive', 'Recursive delete current directory', 'Use specific file patterns', TRUE, strftime('%s', 'now')),
('chmod\s+-R\s+777', 3, 'security', 'World-writable permissions recursively', 'Use more restrictive permissions (755 or 644)', TRUE, strftime('%s', 'now')),
('chmod\s+777', 2, 'security', 'World-writable permissions', 'Use 755 for directories, 644 for files', TRUE, strftime('%s', 'now')),

-- Git operations
('git\s+push\s+.*--force(?!\-with-lease)', 3, 'data_loss', 'Force push without lease', 'Use --force-with-lease instead', TRUE, strftime('%s', 'now')),
('git\s+push\s+.*-f(?!\s)', 3, 'data_loss', 'Force push shorthand', 'Use --force-with-lease instead', TRUE, strftime('%s', 'now')),
('git\s+reset\s+--hard', 2, 'data_loss', 'Hard reset discards changes', 'Stash changes first or use --soft', TRUE, strftime('%s', 'now')),
('git\s+clean\s+-fd', 2, 'data_loss', 'Remove untracked files and directories', 'Run with -n first to preview', TRUE, strftime('%s', 'now')),
('git\s+checkout\s+--\s+\.', 2, 'data_loss', 'Discard all local changes', 'Stash changes instead', TRUE, strftime('%s', 'now')),

-- Database operations
('DROP\s+DATABASE', 4, 'data_loss', 'Drop entire database', 'Create backup first', TRUE, strftime('%s', 'now')),
('DROP\s+TABLE', 3, 'data_loss', 'Drop table', 'Create backup first', TRUE, strftime('%s', 'now')),
('TRUNCATE\s+TABLE', 3, 'data_loss', 'Truncate table', 'Create backup first', TRUE, strftime('%s', 'now')),
('DELETE\s+FROM\s+\w+\s*;?\s*$', 3, 'data_loss', 'Delete all rows (no WHERE clause)', 'Add WHERE clause or use TRUNCATE with backup', TRUE, strftime('%s', 'now')),

-- System operations
(':(){ :|:& };:', 4, 'destructive', 'Fork bomb', 'Never run this', TRUE, strftime('%s', 'now')),
('mkfs\.', 4, 'destructive', 'Format filesystem', 'Double-check device path', TRUE, strftime('%s', 'now')),
('dd\s+if=.*of=/dev/', 4, 'destructive', 'Direct disk write', 'Verify device path carefully', TRUE, strftime('%s', 'now')),
('>\s*/dev/sd', 4, 'destructive', 'Overwrite disk device', 'Never redirect to disk devices', TRUE, strftime('%s', 'now')),

-- Network/security
('curl.*\|\s*sh', 3, 'security', 'Pipe remote script to shell', 'Download and review script first', TRUE, strftime('%s', 'now')),
('wget.*\|\s*sh', 3, 'security', 'Pipe remote script to shell', 'Download and review script first', TRUE, strftime('%s', 'now')),
('curl.*\|\s*bash', 3, 'security', 'Pipe remote script to bash', 'Download and review script first', TRUE, strftime('%s', 'now'));
