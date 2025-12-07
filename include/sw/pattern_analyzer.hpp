#pragma once

/**
 * sw - Pattern analyzer for alias and typo detection
 */

#include "sw/types.hpp"
#include "sw/database.hpp"
#include <string>
#include <string_view>
#include <vector>

namespace sw {

/**
 * Configuration for pattern analysis
 */
struct AnalyzerConfig {
    // Alias detection
    int alias_min_frequency = 5;
    int alias_min_length = 15;
    double alias_min_score = 0.3;
    double similarity_threshold = 0.85;
    
    // Typo detection
    int typo_max_edit_distance = 3;
    double typo_min_similarity = 0.7;
    int64_t typo_max_time_gap_ms = 30000;
    
    // Analysis scheduling
    int analysis_batch_size = 500;
    int analysis_interval_seconds = 300;
};

/**
 * Alias candidate with scoring information
 */
struct AliasCandidate {
    std::string template_str;
    std::string suggested_alias;
    int64_t use_count;
    double avg_length;
    double frequency_score;
    double length_score;
    double success_score;
    double overall_score;
    int64_t keystroke_savings;
};

/**
 * Typo correction candidate
 */
struct TypoCandidate {
    std::string typo_command;
    std::string correction_command;
    int edit_distance;
    double similarity;
    int64_t time_gap_ms;
    double confidence;
};

/**
 * Pattern analyzer for detecting alias candidates and typo patterns
 */
class PatternAnalyzer {
public:
    PatternAnalyzer();
    explicit PatternAnalyzer(AnalyzerConfig config);
    
    /**
     * Analyze recent commands and detect alias candidates
     */
    std::vector<AliasCandidate> detect_alias_candidates(
        const std::vector<Command>& commands
    ) const;
    
    /**
     * Detect typo patterns within a session
     */
    std::vector<TypoCandidate> detect_typo_patterns(
        const std::vector<Command>& session_commands
    ) const;
    
    /**
     * Calculate alias potential score for a template
     */
    double calculate_alias_score(
        int64_t use_count,
        double avg_length,
        double success_rate,
        Timestamp last_seen
    ) const;
    
    /**
     * Calculate typo confidence score
     */
    double calculate_typo_confidence(
        double similarity,
        int64_t time_gap_ms,
        bool same_base_command,
        int edit_distance
    ) const;
    
    /**
     * Check if a failed command is likely a typo
     */
    bool is_likely_typo(const Command& failed_cmd) const;
    
    /**
     * Find potential correction for a typo
     */
    std::optional<TypoCandidate> find_correction(
        const Command& failed_cmd,
        const std::vector<Command>& subsequent_commands
    ) const;
    
    /**
     * Cluster similar command templates
     */
    std::vector<std::vector<std::string>> cluster_similar_templates(
        const std::vector<std::string>& templates
    ) const;

private:
    AnalyzerConfig config_;
    
    // Template grouping
    struct TemplateStats {
        int64_t count = 0;
        std::vector<std::string> examples;
        int64_t total_chars = 0;
        int64_t successful = 0;
    };
    
    std::unordered_map<std::string, TemplateStats> group_by_template(
        const std::vector<Command>& commands
    ) const;
    
    double normalize_score(double value, double min_val, double max_val) const;
    bool is_existing_alias(const std::string& template_str) const;
};

/**
 * Background analysis worker
 */
class AnalysisWorker {
public:
    AnalysisWorker(Database& db, AnalyzerConfig config);
    
    /**
     * Run a single analysis cycle
     */
    void run_cycle();
    
    /**
     * Analyze unprocessed commands
     */
    void analyze_commands();
    
    /**
     * Update alias scores
     */
    void update_alias_scores();
    
    /**
     * Aggregate daily statistics
     */
    void aggregate_daily_stats();
    
    /**
     * Clean up old data
     */
    void cleanup_old_data(int retention_days);

private:
    Database& db_;
    PatternAnalyzer analyzer_;
    AnalyzerConfig config_;
};

} // namespace sw
