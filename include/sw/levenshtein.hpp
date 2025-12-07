#pragma once

/**
 * sw - Levenshtein distance and string similarity utilities
 */

#include <string>
#include <string_view>
#include <vector>
#include <optional>
#include <algorithm>
#include <cstddef>
#include <cmath>
#include <utility>

namespace sw::utils {

/**
 * Calculate Levenshtein edit distance between two strings
 * 
 * @param s1 First string
 * @param s2 Second string
 * @return Number of single-character edits (insertions, deletions, substitutions)
 */
inline int levenshtein_distance(std::string_view s1, std::string_view s2) {
    const size_t m = s1.size();
    const size_t n = s2.size();
    
    if (m == 0) return static_cast<int>(n);
    if (n == 0) return static_cast<int>(m);
    
    // Use two rows instead of full matrix for space efficiency
    std::vector<int> prev_row(n + 1);
    std::vector<int> curr_row(n + 1);
    
    // Initialize first row
    for (size_t j = 0; j <= n; ++j) {
        prev_row[j] = static_cast<int>(j);
    }
    
    for (size_t i = 1; i <= m; ++i) {
        curr_row[0] = static_cast<int>(i);
        
        for (size_t j = 1; j <= n; ++j) {
            int cost = (s1[i - 1] == s2[j - 1]) ? 0 : 1;
            
            curr_row[j] = std::min({
                prev_row[j] + 1,      // deletion
                curr_row[j - 1] + 1,  // insertion
                prev_row[j - 1] + cost // substitution
            });
        }
        
        std::swap(prev_row, curr_row);
    }
    
    return prev_row[n];
}

/**
 * Calculate Damerau-Levenshtein distance (includes transpositions)
 */
inline int damerau_levenshtein_distance(std::string_view s1, std::string_view s2) {
    const size_t m = s1.size();
    const size_t n = s2.size();
    
    if (m == 0) return static_cast<int>(n);
    if (n == 0) return static_cast<int>(m);
    
    // Full matrix needed for transposition check
    std::vector<std::vector<int>> d(m + 1, std::vector<int>(n + 1));
    
    for (size_t i = 0; i <= m; ++i) d[i][0] = static_cast<int>(i);
    for (size_t j = 0; j <= n; ++j) d[0][j] = static_cast<int>(j);
    
    for (size_t i = 1; i <= m; ++i) {
        for (size_t j = 1; j <= n; ++j) {
            int cost = (s1[i - 1] == s2[j - 1]) ? 0 : 1;
            
            d[i][j] = std::min({
                d[i - 1][j] + 1,      // deletion
                d[i][j - 1] + 1,      // insertion
                d[i - 1][j - 1] + cost // substitution
            });
            
            // Check for transposition
            if (i > 1 && j > 1 && 
                s1[i - 1] == s2[j - 2] && 
                s1[i - 2] == s2[j - 1]) {
                d[i][j] = std::min(d[i][j], d[i - 2][j - 2] + cost);
            }
        }
    }
    
    return d[m][n];
}

/**
 * Calculate string similarity as a ratio (0.0 to 1.0)
 * 
 * @param s1 First string
 * @param s2 Second string
 * @return Similarity ratio where 1.0 means identical
 */
inline double string_similarity(std::string_view s1, std::string_view s2) {
    if (s1.empty() && s2.empty()) return 1.0;
    if (s1.empty() || s2.empty()) return 0.0;
    
    int distance = levenshtein_distance(s1, s2);
    size_t max_len = std::max(s1.size(), s2.size());
    
    return 1.0 - (static_cast<double>(distance) / static_cast<double>(max_len));
}

/**
 * Check if two strings are similar within a threshold
 */
inline bool are_similar(std::string_view s1, std::string_view s2, double threshold = 0.8) {
    return string_similarity(s1, s2) >= threshold;
}

/**
 * Find the most similar string in a collection
 * 
 * @param target String to match
 * @param candidates Collection of candidates
 * @param min_similarity Minimum similarity threshold
 * @return Pair of (best match, similarity) or nullopt if none above threshold
 */
template<typename Container>
std::optional<std::pair<std::string, double>> find_most_similar(
    std::string_view target,
    const Container& candidates,
    double min_similarity = 0.5
) {
    std::string best_match;
    double best_similarity = 0.0;
    
    for (const auto& candidate : candidates) {
        double sim = string_similarity(target, candidate);
        if (sim > best_similarity && sim >= min_similarity) {
            best_similarity = sim;
            best_match = candidate;
        }
    }
    
    if (best_similarity >= min_similarity) {
        return std::make_pair(best_match, best_similarity);
    }
    
    return std::nullopt;
}

/**
 * Check if s2 could be a typo of s1 (common typo patterns)
 */
inline bool is_likely_typo_of(std::string_view typo, std::string_view correct) {
    if (typo == correct) return false;
    
    // Must be similar length
    int len_diff = static_cast<int>(typo.size()) - static_cast<int>(correct.size());
    if (std::abs(len_diff) > 2) return false;
    
    // Check edit distance
    int dist = levenshtein_distance(typo, correct);
    
    // Maximum edit distance based on string length
    int max_dist = std::min(3, static_cast<int>(correct.size()) / 3 + 1);
    
    return dist <= max_dist;
}

/**
 * Common typo patterns
 */
struct TypoAnalysis {
    bool is_transposition = false;  // Adjacent characters swapped
    bool is_insertion = false;      // Extra character added
    bool is_deletion = false;       // Character missing
    bool is_substitution = false;   // Character replaced
    bool is_adjacent_key = false;   // Keyboard proximity error
};

/**
 * Analyze what type of typo this might be
 */
inline TypoAnalysis analyze_typo(std::string_view typo, std::string_view correct) {
    TypoAnalysis result;
    
    size_t len_diff = typo.size() > correct.size() 
        ? typo.size() - correct.size() 
        : correct.size() - typo.size();
    
    if (len_diff == 0) {
        // Same length - check for transposition or substitution
        int diff_count = 0;
        for (size_t i = 0; i < typo.size(); ++i) {
            if (typo[i] != correct[i]) ++diff_count;
        }
        
        if (diff_count == 2) {
            // Check for transposition
            for (size_t i = 0; i < typo.size() - 1; ++i) {
                if (typo[i] == correct[i + 1] && typo[i + 1] == correct[i]) {
                    result.is_transposition = true;
                    break;
                }
            }
        }
        
        if (!result.is_transposition && diff_count > 0) {
            result.is_substitution = true;
        }
    } else if (typo.size() > correct.size()) {
        result.is_insertion = true;
    } else {
        result.is_deletion = true;
    }
    
    return result;
}

} // namespace sw::utils
