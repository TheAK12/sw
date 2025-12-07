#pragma once

/**
 * sw - Database interface
 * 
 * Thread-safe SQLite wrapper with connection pooling
 */

#include "sw/types.hpp"
#include <string>
#include <string_view>
#include <vector>
#include <optional>
#include <mutex>
#include <memory>
#include <thread>
#include <condition_variable>
#include <atomic>

// Forward declare sqlite3
struct sqlite3;
struct sqlite3_stmt;

namespace sw {

/**
 * RAII wrapper for SQLite statement
 */
class Statement {
public:
    Statement(sqlite3_stmt* stmt);
    ~Statement();
    
    Statement(const Statement&) = delete;
    Statement& operator=(const Statement&) = delete;
    Statement(Statement&& other) noexcept;
    Statement& operator=(Statement&& other) noexcept;
    
    // Binding
    void bind(int index, int value);
    void bind(int index, int64_t value);
    void bind(int index, double value);
    void bind(int index, std::string_view value);
    void bind_null(int index);
    
    // Execution
    bool step();  // Returns true if row available
    void reset();
    
    // Column access
    int column_int(int index);
    int64_t column_int64(int index);
    double column_double(int index);
    std::string column_text(int index);
    bool column_is_null(int index);
    
private:
    sqlite3_stmt* stmt_;
};

/**
 * Database connection and operations
 */
class Database {
public:
    explicit Database(const std::string& path);
    ~Database();
    
    Database(const Database&) = delete;
    Database& operator=(const Database&) = delete;
    
    // Initialize schema
    Result<void> initialize();
    
    // Session operations
    Result<int64_t> create_session(const Session& session);
    Result<void> end_session(int64_t session_id, Timestamp ended_at);
    Result<std::optional<Session>> get_session(const std::string& session_id);
    
    // Command operations
    Result<int64_t> insert_command(const Command& cmd);
    Result<std::vector<Command>> get_recent_commands(int limit = 100);
    Result<std::vector<Command>> get_session_commands(int64_t session_id);
    Result<std::vector<Command>> get_failed_commands_unanalyzed(int limit = 100);
    Result<void> mark_command_as_typo_correction(int64_t cmd_id, int64_t corrects_id);
    
    // Project operations
    Result<int64_t> get_or_create_project(const std::string& path);
    Result<std::optional<Project>> get_project(int64_t id);
    Result<std::vector<Project>> get_all_projects();
    
    // Template operations
    Result<int64_t> upsert_template(const CommandTemplate& tmpl);
    Result<void> link_command_to_template(int64_t cmd_id, int64_t template_id);
    Result<std::vector<CommandTemplate>> get_alias_candidates(double min_score = 0.3, int limit = 20);
    Result<void> update_template_score(int64_t template_id, double score, const std::string& suggested_alias);
    
    // Alias suggestion operations
    Result<int64_t> create_alias_suggestion(const AliasSuggestion& suggestion);
    Result<std::vector<AliasSuggestion>> get_pending_suggestions(int limit = 10);
    Result<void> update_suggestion_status(int64_t id, AliasSuggestion::Status status);
    
    // Typo pattern operations
    Result<void> upsert_typo_pattern(const TypoPattern& pattern);
    Result<std::vector<TypoPattern>> get_typo_patterns(double min_confidence = 0.5, int limit = 50);
    
    // Risk pattern operations
    Result<std::vector<RiskyPattern>> get_risky_patterns();
    Result<void> log_risky_command(int64_t cmd_id, int64_t pattern_id, const std::string& action, bool confirmed);
    
    // Statistics
    Result<ipc::StatsResponse> get_stats();
    Result<DailyStats> get_daily_stats(const std::string& date);
    Result<void> update_daily_stats(const DailyStats& stats);
    
    // Maintenance
    Result<void> vacuum();
    Result<void> archive_old_commands(Timestamp before);
    Result<int64_t> get_database_size();
    
    // Raw query (for debugging/testing)
    Result<void> execute(const std::string& sql);
    
private:
    Statement prepare(const std::string& sql);
    Result<void> execute_schema(const std::string& schema_sql);
    std::string get_project_name_from_path(const std::string& path);
    
    sqlite3* db_;
    std::string path_;
    mutable std::mutex mutex_;
};

/**
 * Database manager with write batching
 */
class DatabaseManager {
public:
    explicit DatabaseManager(const std::string& db_path);
    ~DatabaseManager();
    
    // Get database reference (thread-safe)
    Database& db();
    
    // Queue write for batching
    void queue_command(Command cmd);
    
    // Flush queued writes
    void flush();
    
    // Start/stop background flushing
    void start_background_flush(Duration interval);
    void stop_background_flush();
    
private:
    void flush_worker();
    
    std::unique_ptr<Database> db_;
    
    std::vector<Command> write_queue_;
    std::mutex queue_mutex_;
    
    std::atomic<bool> running_{false};
    std::thread flush_thread_;
    std::condition_variable flush_cv_;
};

} // namespace sw
