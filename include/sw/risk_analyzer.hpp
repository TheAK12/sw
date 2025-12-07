#pragma once

/**
 * sw - Risk analyzer for dangerous command detection
 */

#include "sw/types.hpp"
#include <string>
#include <string_view>
#include <vector>
#include <regex>
#include <unordered_map>

namespace sw {

/**
 * Context information for risk assessment
 */
struct RiskContext {
    std::string working_directory;
    std::optional<std::string> git_root;
    std::optional<bool> git_has_uncommitted_changes;
    std::optional<std::string> project_type;
};

/**
 * Risk analyzer for detecting dangerous commands
 */
class RiskAnalyzer {
public:
    RiskAnalyzer();
    
    /**
     * Load risky patterns from database
     */
    void load_patterns(const std::vector<RiskyPattern>& patterns);
    
    /**
     * Assess risk of a command
     */
    RiskAssessment assess(std::string_view command, const RiskContext& context) const;
    
    /**
     * Quick check if command matches any risky pattern (for caching)
     */
    bool is_potentially_risky(std::string_view command) const;
    
    /**
     * Get all loaded patterns
     */
    const std::vector<RiskyPattern>& patterns() const;
    
    /**
     * Add a custom risky pattern
     */
    void add_pattern(RiskyPattern pattern);

private:
    struct CompiledPattern {
        RiskyPattern pattern;
        std::regex regex;
    };
    
    std::vector<CompiledPattern> compiled_patterns_;
    
    // Pattern matching
    std::vector<const CompiledPattern*> match_patterns(std::string_view command) const;
    
    // Context-aware risk adjustment
    RiskLevel adjust_risk_for_context(
        RiskLevel base_risk,
        const RiskContext& context,
        std::vector<std::string>& reasons
    ) const;
    
    // Helpers
    bool is_production_context(const std::string& path) const;
    bool is_test_context(const std::string& path) const;
};

/**
 * Built-in risky patterns (loaded by default)
 */
namespace builtin_patterns {

inline std::vector<RiskyPattern> get_default_patterns() {
    std::vector<RiskyPattern> patterns;
    auto now = std::chrono::system_clock::now();
    
    // Destructive file operations
    patterns.push_back({
        .id = 0,
        .pattern = R"(rm\s+-rf\s+/)",
        .risk_level = RiskLevel::Critical,
        .category = RiskyPattern::Category::Destructive,
        .description = "Recursive force delete from root",
        .safer_alternative = "Specify exact path instead of /",
        .requires_confirmation = true,
        .is_builtin = true,
        .created_at = now
    });
    
    patterns.push_back({
        .id = 0,
        .pattern = R"(rm\s+-rf\s+\*)",
        .risk_level = RiskLevel::Critical,
        .category = RiskyPattern::Category::Destructive,
        .description = "Recursive force delete with wildcard",
        .safer_alternative = "List files first with ls, then delete specific items",
        .requires_confirmation = true,
        .is_builtin = true,
        .created_at = now
    });
    
    patterns.push_back({
        .id = 0,
        .pattern = R"(rm\s+-rf\s+~)",
        .risk_level = RiskLevel::Critical,
        .category = RiskyPattern::Category::Destructive,
        .description = "Recursive force delete home directory",
        .safer_alternative = "Specify exact subdirectory",
        .requires_confirmation = true,
        .is_builtin = true,
        .created_at = now
    });
    
    // Git operations
    patterns.push_back({
        .id = 0,
        .pattern = R"(git\s+push\s+.*--force(?!-with-lease))",
        .risk_level = RiskLevel::High,
        .category = RiskyPattern::Category::DataLoss,
        .description = "Force push without lease protection",
        .safer_alternative = "Use --force-with-lease instead",
        .requires_confirmation = true,
        .is_builtin = true,
        .created_at = now
    });
    
    patterns.push_back({
        .id = 0,
        .pattern = R"(git\s+reset\s+--hard)",
        .risk_level = RiskLevel::Medium,
        .category = RiskyPattern::Category::DataLoss,
        .description = "Hard reset discards uncommitted changes",
        .safer_alternative = "Stash changes first with 'git stash'",
        .requires_confirmation = true,
        .is_builtin = true,
        .created_at = now
    });
    
    patterns.push_back({
        .id = 0,
        .pattern = R"(git\s+clean\s+-fd)",
        .risk_level = RiskLevel::Medium,
        .category = RiskyPattern::Category::DataLoss,
        .description = "Remove untracked files and directories",
        .safer_alternative = "Run with -n first to preview",
        .requires_confirmation = true,
        .is_builtin = true,
        .created_at = now
    });
    
    // Database operations
    patterns.push_back({
        .id = 0,
        .pattern = R"(DROP\s+DATABASE)",
        .risk_level = RiskLevel::Critical,
        .category = RiskyPattern::Category::DataLoss,
        .description = "Drop entire database",
        .safer_alternative = "Create backup first",
        .requires_confirmation = true,
        .is_builtin = true,
        .created_at = now
    });
    
    patterns.push_back({
        .id = 0,
        .pattern = R"(DROP\s+TABLE)",
        .risk_level = RiskLevel::High,
        .category = RiskyPattern::Category::DataLoss,
        .description = "Drop table",
        .safer_alternative = "Create backup first",
        .requires_confirmation = true,
        .is_builtin = true,
        .created_at = now
    });
    
    // Security risks
    patterns.push_back({
        .id = 0,
        .pattern = R"(chmod\s+-R\s+777)",
        .risk_level = RiskLevel::High,
        .category = RiskyPattern::Category::Security,
        .description = "World-writable permissions recursively",
        .safer_alternative = "Use more restrictive permissions (755 or 644)",
        .requires_confirmation = true,
        .is_builtin = true,
        .created_at = now
    });
    
    patterns.push_back({
        .id = 0,
        .pattern = R"(curl.*\|\s*(sh|bash))",
        .risk_level = RiskLevel::High,
        .category = RiskyPattern::Category::Security,
        .description = "Pipe remote script to shell",
        .safer_alternative = "Download and review script first",
        .requires_confirmation = true,
        .is_builtin = true,
        .created_at = now
    });
    
    return patterns;
}

} // namespace builtin_patterns

} // namespace sw
