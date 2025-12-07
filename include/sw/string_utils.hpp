#pragma once

/**
 * sw - String utilities
 */

#include <string>
#include <string_view>
#include <vector>
#include <algorithm>
#include <cctype>
#include <cstdint>

namespace sw::utils {

/**
 * Trim whitespace from both ends
 */
inline std::string trim(std::string_view str) {
    auto start = std::find_if_not(str.begin(), str.end(), ::isspace);
    auto end = std::find_if_not(str.rbegin(), str.rend(), ::isspace).base();
    return (start < end) ? std::string(start, end) : std::string();
}

/**
 * Split string by delimiter
 */
inline std::vector<std::string> split(std::string_view str, char delimiter) {
    std::vector<std::string> result;
    size_t start = 0;
    size_t end;
    
    while ((end = str.find(delimiter, start)) != std::string_view::npos) {
        if (end > start) {
            result.emplace_back(str.substr(start, end - start));
        }
        start = end + 1;
    }
    
    if (start < str.size()) {
        result.emplace_back(str.substr(start));
    }
    
    return result;
}

/**
 * Convert to lowercase
 */
inline std::string to_lower(std::string_view str) {
    std::string result(str);
    std::transform(result.begin(), result.end(), result.begin(), ::tolower);
    return result;
}

/**
 * Check if string starts with prefix
 */
inline bool starts_with(std::string_view str, std::string_view prefix) {
    return str.size() >= prefix.size() && str.substr(0, prefix.size()) == prefix;
}

/**
 * Check if string ends with suffix
 */
inline bool ends_with(std::string_view str, std::string_view suffix) {
    return str.size() >= suffix.size() && 
           str.substr(str.size() - suffix.size()) == suffix;
}

/**
 * Check if string contains substring
 */
inline bool contains(std::string_view str, std::string_view substr) {
    return str.find(substr) != std::string_view::npos;
}

/**
 * Replace all occurrences of 'from' with 'to'
 */
inline std::string replace_all(
    std::string_view str, 
    std::string_view from, 
    std::string_view to
) {
    std::string result;
    result.reserve(str.size());
    
    size_t pos = 0;
    size_t last_pos = 0;
    
    while ((pos = str.find(from, last_pos)) != std::string_view::npos) {
        result.append(str.substr(last_pos, pos - last_pos));
        result.append(to);
        last_pos = pos + from.size();
    }
    
    result.append(str.substr(last_pos));
    return result;
}

/**
 * Generate SHA256 hash of string (hex encoded)
 */
std::string sha256_hex(std::string_view input);

/**
 * Generate simple hash for quick lookup
 */
inline uint64_t quick_hash(std::string_view str) {
    uint64_t hash = 14695981039346656037ULL;
    for (char c : str) {
        hash ^= static_cast<uint64_t>(c);
        hash *= 1099511628211ULL;
    }
    return hash;
}

} // namespace sw::utils
