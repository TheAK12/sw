#pragma once

/**
 * sw - Privacy filter
 * 
 * Sanitizes commands to remove sensitive information
 */

#include "sw/types.hpp"
#include <string>
#include <string_view>
#include <vector>
#include <regex>

namespace sw {

/**
 * Privacy filter configuration
 */
struct PrivacyFilterConfig {
    std::vector<std::string> redact_patterns;
    std::vector<std::string> sensitive_env_vars;
    bool redact_high_entropy = true;
    double entropy_threshold = 4.5;
    int min_entropy_length = 20;
};

/**
 * Privacy filter for sanitizing commands
 */
class PrivacyFilter {
public:
    PrivacyFilter();
    explicit PrivacyFilter(PrivacyFilterConfig config);
    
    /**
     * Filter a command, redacting sensitive information
     */
    std::string filter(std::string_view command) const;
    
    /**
     * Check if a string contains high-entropy (potentially secret) data
     */
    bool contains_high_entropy(std::string_view text) const;
    
    /**
     * Add a custom redaction pattern
     */
    void add_pattern(const std::string& pattern);
    
    /**
     * Add a sensitive environment variable name
     */
    void add_sensitive_env_var(const std::string& var_name);
    
private:
    std::string redact_builtin_patterns(std::string_view input) const;
    std::string redact_env_vars(std::string_view input) const;
    std::string redact_sensitive_flags(std::string_view input) const;
    std::string redact_custom_patterns(std::string_view input) const;
    std::string redact_high_entropy_strings(std::string_view input) const;
    
    double calculate_entropy(std::string_view text) const;
    
    PrivacyFilterConfig config_;
    std::vector<std::regex> builtin_patterns_;
    std::vector<std::regex> custom_patterns_;
};

// Default patterns
namespace privacy_patterns {
    // API keys and tokens
    constexpr std::string_view API_KEY = R"((api[_-]?key|apikey|token|secret|password|passwd|pwd)\s*[=:]\s*\S+)";
    constexpr std::string_view BEARER = R"((Bearer|Basic)\s+[A-Za-z0-9+/=]+)";
    constexpr std::string_view GITHUB_TOKEN = R"(ghp_[A-Za-z0-9]{36})";
    constexpr std::string_view OPENAI_KEY = R"(sk-[A-Za-z0-9]{48})";
    constexpr std::string_view AWS_KEY = R"(AKIA[A-Z0-9]{16})";
    constexpr std::string_view AWS_SECRET = R"([A-Za-z0-9/+=]{40})";
    
    // Inline env vars
    constexpr std::string_view ENV_VAR = R"(([A-Z_][A-Z0-9_]*)=(\S+)(\s|$))";
    
    // Sensitive flags
    constexpr std::string_view PASSWORD_FLAG = R"(-p\s+\S+|--password\s+\S+|--password=\S+)";
    constexpr std::string_view TOKEN_FLAG = R"(--token\s+\S+|--token=\S+)";
}

} // namespace sw
