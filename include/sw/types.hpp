#pragma once

/**
 * sw - Privacy-First Terminal Workflow Assistant
 * 
 * Core type definitions and data structures
 */

#include <string>
#include <string_view>
#include <vector>
#include <optional>
#include <chrono>
#include <cstdint>
#include <variant>
#include <functional>

namespace sw {

// =============================================================================
// Time Types
// =============================================================================

using Timestamp = std::chrono::system_clock::time_point;
using Duration = std::chrono::milliseconds;

inline int64_t to_unix_ms(Timestamp ts) {
    return std::chrono::duration_cast<std::chrono::milliseconds>(
        ts.time_since_epoch()
    ).count();
}

inline Timestamp from_unix_ms(int64_t ms) {
    return Timestamp{std::chrono::milliseconds{ms}};
}

// =============================================================================
// Command Types
// =============================================================================

enum class CommandType : uint8_t {
    Build,
    Test,
    Run,
    Git,
    File,
    Network,
    Database,
    System,
    Editor,
    Other
};

constexpr std::string_view command_type_to_string(CommandType type) {
    switch (type) {
        case CommandType::Build:    return "build";
        case CommandType::Test:     return "test";
        case CommandType::Run:      return "run";
        case CommandType::Git:      return "git";
        case CommandType::File:     return "file";
        case CommandType::Network:  return "network";
        case CommandType::Database: return "db";
        case CommandType::System:   return "system";
        case CommandType::Editor:   return "editor";
        case CommandType::Other:    return "other";
    }
    return "unknown";
}

enum class RiskLevel : uint8_t {
    Safe = 0,
    Low = 1,
    Medium = 2,
    High = 3,
    Critical = 4
};

enum class ShellType : uint8_t {
    Bash,
    Zsh,
    Fish,
    Unknown
};

// =============================================================================
// Core Data Structures
// =============================================================================

/**
 * Represents a single command execution
 */
struct Command {
    int64_t id = 0;
    
    // Command content
    std::string raw_command;
    std::string normalized_command;
    std::string command_hash;
    
    // Context
    int64_t session_id = 0;
    int64_t project_id = 0;
    std::string working_directory;
    
    // Execution info
    Timestamp executed_at;
    std::optional<Duration> duration;
    std::optional<int> exit_code;
    
    // Classification
    CommandType type = CommandType::Other;
    RiskLevel risk_level = RiskLevel::Safe;
    
    // Analysis flags
    bool is_alias_candidate = false;
    bool is_typo_source = false;
    bool is_typo_correction = false;
    std::optional<int64_t> typo_corrects_id;
    
    int sequence_in_session = 0;
};

/**
 * Represents a shell session
 */
struct Session {
    int64_t id = 0;
    std::string session_id;  // UUID
    ShellType shell_type = ShellType::Unknown;
    Timestamp started_at;
    std::optional<Timestamp> ended_at;
    std::string working_directory;
    std::string hostname;
};

/**
 * Represents a project/repository
 */
struct Project {
    int64_t id = 0;
    std::string path;
    std::string name;
    std::optional<std::string> git_remote_url;
    std::optional<std::string> detected_type;
    Timestamp first_seen_at;
    Timestamp last_accessed_at;
    int64_t total_commands = 0;
};

/**
 * Command template for pattern matching
 */
struct CommandTemplate {
    int64_t id = 0;
    std::string template_str;
    std::string base_command;
    CommandType type = CommandType::Other;
    
    // Statistics
    int64_t total_uses = 0;
    int64_t successful_uses = 0;
    int64_t failed_uses = 0;
    
    Timestamp first_seen_at;
    Timestamp last_seen_at;
    std::optional<double> avg_duration_ms;
    
    // Suggestions
    std::optional<std::string> suggested_alias;
    double alias_potential_score = 0.0;
};

/**
 * Alias suggestion
 */
struct AliasSuggestion {
    int64_t id = 0;
    int64_t template_id = 0;
    
    std::string original_command;
    std::string suggested_alias;
    std::string expansion;
    
    double frequency_score = 0.0;
    double length_savings_score = 0.0;
    double overall_score = 0.0;
    
    enum class Status { Pending, Accepted, Rejected, Applied };
    Status status = Status::Pending;
    
    Timestamp created_at;
    std::optional<Timestamp> reviewed_at;
    
    int64_t times_used = 0;
    int64_t estimated_time_saved_ms = 0;
};

/**
 * Detected typo pattern
 */
struct TypoPattern {
    int64_t id = 0;
    std::string typo_command;
    std::string correction_command;
    
    int levenshtein_distance = 0;
    double similarity_score = 0.0;
    
    int64_t occurrence_count = 1;
    Timestamp first_seen_at;
    Timestamp last_seen_at;
    
    double confidence_score = 0.0;
};

/**
 * Risky command pattern
 */
struct RiskyPattern {
    int64_t id = 0;
    std::string pattern;  // Regex
    RiskLevel risk_level = RiskLevel::Low;
    
    enum class Category { Destructive, DataLoss, Security, Network, Performance };
    Category category = Category::Destructive;
    
    std::string description;
    std::optional<std::string> safer_alternative;
    bool requires_confirmation = true;
    bool is_builtin = true;
    
    Timestamp created_at;
};

/**
 * Risk assessment result
 */
struct RiskAssessment {
    RiskLevel level = RiskLevel::Safe;
    std::vector<std::string> reasons;
    
    struct Alternative {
        std::string original;
        std::string suggested;
        std::string reason;
    };
    std::vector<Alternative> alternatives;
    
    bool requires_confirmation = false;
    std::vector<int64_t> matched_pattern_ids;
};

/**
 * Daily statistics
 */
struct DailyStats {
    int64_t id = 0;
    std::string date;  // YYYY-MM-DD
    std::optional<int64_t> project_id;
    
    int64_t total_commands = 0;
    int64_t successful_commands = 0;
    int64_t failed_commands = 0;
    
    int64_t build_commands = 0;
    int64_t test_commands = 0;
    int64_t git_commands = 0;
    
    int64_t typo_count = 0;
    int64_t risky_commands_executed = 0;
    int64_t risky_commands_cancelled = 0;
    
    int64_t estimated_keystrokes_saved = 0;
    int64_t estimated_time_saved_ms = 0;
};

// =============================================================================
// IPC Message Types
// =============================================================================

namespace ipc {

enum class MessageType : uint8_t {
    // Requests
    CmdLog = 1,
    CmdPreCheck = 2,
    QuerySuggestions = 3,
    QueryStats = 4,
    ConfigUpdate = 5,
    StatusQuery = 6,
    
    // Responses
    Ok = 100,
    Error = 101,
    RiskAssessment = 102,
    Suggestions = 103,
    Stats = 104,
    Status = 105
};

/**
 * Command log request from shell
 */
struct CmdLogRequest {
    std::string raw_command;
    std::string working_directory;
    std::string session_id;
    int64_t timestamp_ms = 0;
    std::optional<int> exit_code;
    std::optional<int64_t> duration_ms;
    
    // Git context (optional)
    std::optional<std::string> git_root;
    std::optional<std::string> git_branch;
    std::optional<bool> git_dirty;
};

/**
 * Pre-execution check request
 */
struct CmdPreCheckRequest {
    std::string command;
    std::string working_directory;
    std::optional<std::string> git_root;
    std::optional<bool> git_dirty;
};

/**
 * Pre-execution check response
 */
struct CmdPreCheckResponse {
    bool allow = true;
    RiskLevel risk_level = RiskLevel::Safe;
    std::vector<std::string> reasons;
    std::vector<RiskAssessment::Alternative> alternatives;
    bool requires_confirmation = false;
};

/**
 * Suggestions response
 */
struct SuggestionsResponse {
    std::vector<AliasSuggestion> alias_suggestions;
    std::vector<TypoPattern> typo_patterns;
};

/**
 * Stats response
 */
struct StatsResponse {
    int64_t total_commands = 0;
    int64_t unique_commands = 0;
    int64_t total_sessions = 0;
    int64_t active_days = 0;
    
    struct CommandCount {
        std::string command;
        int64_t count;
    };
    std::vector<CommandCount> top_commands;
    
    struct DirectoryCount {
        std::string directory;
        int64_t count;
    };
    std::vector<DirectoryCount> top_directories;
    
    // Optional time-based stats
    std::optional<int64_t> keystrokes_saved;
    std::optional<int64_t> time_saved_ms;
};

/**
 * Daemon status response
 */
struct StatusResponse {
    bool daemon_running = false;
    int64_t uptime_seconds = 0;
    int64_t commands_logged = 0;
    int64_t database_size_bytes = 0;
    std::string version;
};

} // namespace ipc

// =============================================================================
// Configuration
// =============================================================================

struct Config {
    struct General {
        ShellType shell = ShellType::Unknown;  // auto-detect
        std::string data_dir;  // ~/.sw by default
        int retention_days = 90;
    } general;
    
    struct Privacy {
        std::vector<std::string> redact_patterns;
        std::vector<std::string> sensitive_env_vars;
        bool redact_high_entropy = true;
    } privacy;
    
    struct Guard {
        bool enabled = false;
        RiskLevel min_risk_level = RiskLevel::Medium;
    } guard;
    
    struct Suggestions {
        int min_frequency = 5;
        int min_length = 15;
        double min_score = 0.3;
    } suggestions;
    
    struct Daemon {
        int port = 0;  // 0 = Unix socket only
        std::string socket_path;
        int worker_threads = 2;
        int analysis_interval_seconds = 300;
    } daemon;
};

// =============================================================================
// Result Types
// =============================================================================

template<typename T>
class Result {
public:
    static Result<T> ok(T value) {
        return Result<T>(std::move(value));
    }
    
    static Result<T> err(std::string error) {
        return Result<T>(std::move(error), false);
    }
    
    bool is_ok() const { return ok_; }
    bool is_err() const { return !ok_; }
    
    const T& value() const { return std::get<T>(data_); }
    T& value() { return std::get<T>(data_); }
    T unwrap() && { return std::move(std::get<T>(data_)); }
    
    const std::string& error() const { return std::get<std::string>(data_); }
    
private:
    Result(T value) : data_(std::move(value)), ok_(true) {}
    Result(std::string error, bool) : data_(std::move(error)), ok_(false) {}
    
    std::variant<T, std::string> data_;
    bool ok_;
};

template<>
class Result<void> {
public:
    static Result<void> ok() { return Result<void>(true); }
    static Result<void> err(std::string error) { return Result<void>(std::move(error)); }
    
    bool is_ok() const { return ok_; }
    bool is_err() const { return !ok_; }
    
    const std::string& error() const { return error_; }
    
private:
    Result(bool) : ok_(true) {}
    Result(std::string error) : error_(std::move(error)), ok_(false) {}
    
    std::string error_;
    bool ok_;
};

// =============================================================================
// Callback Types
// =============================================================================

using LogCallback = std::function<void(std::string_view)>;

} // namespace sw
