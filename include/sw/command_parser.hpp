#pragma once

/**
 * sw - Command parser and normalizer
 */

#include "sw/types.hpp"
#include <string>
#include <string_view>
#include <vector>

namespace sw {

/**
 * Parsed command information
 */
struct ParsedCommand {
    std::string base_command;           // First word (git, make, etc.)
    std::vector<std::string> arguments; // All arguments
    std::vector<std::string> flags;     // Flags only (starting with -)
    std::string template_str;           // Normalized template
    CommandType type;                   // Classified type
};

/**
 * Command parser and normalizer
 */
class CommandParser {
public:
    /**
     * Parse a command string into components
     */
    ParsedCommand parse(std::string_view command) const;
    
    /**
     * Classify a command by type
     */
    CommandType classify(std::string_view command) const;
    
    /**
     * Extract normalized template from command
     * Replaces variable parts with placeholders
     */
    std::string extract_template(std::string_view command) const;
    
    /**
     * Generate a hash for quick command lookup
     */
    std::string hash_command(std::string_view command) const;
    
    /**
     * Generate suggested alias name for a command template
     */
    std::string generate_alias_name(std::string_view template_str) const;
    
    /**
     * Check if command matches a pattern (glob or regex)
     */
    bool matches_pattern(std::string_view command, std::string_view pattern) const;
    
    /**
     * Check if this is a C++ development related command
     */
    bool is_cpp_command(std::string_view command) const;

private:
    std::vector<std::string> tokenize(std::string_view command) const;
    std::string parameterize_paths(std::string_view input) const;
    std::string parameterize_strings(std::string_view input) const;
    std::string parameterize_numbers(std::string_view input) const;
    std::string parameterize_git_refs(std::string_view input) const;
};

// Command classification patterns
namespace cmd_patterns {
    // Build tools
    constexpr std::string_view BUILD_CMDS[] = {
        "make", "cmake", "ninja", "meson", "cargo", "go build",
        "gcc", "g++", "clang", "clang++", "rustc", "javac"
    };
    
    // Test tools
    constexpr std::string_view TEST_CMDS[] = {
        "ctest", "pytest", "jest", "npm test", "go test", "cargo test",
        "make test", "make check"
    };
    
    // Git
    constexpr std::string_view GIT_CMDS[] = {"git"};
    
    // File operations
    constexpr std::string_view FILE_CMDS[] = {
        "ls", "cd", "cp", "mv", "rm", "mkdir", "rmdir", "touch",
        "cat", "head", "tail", "less", "more", "find", "locate"
    };
    
    // Network
    constexpr std::string_view NETWORK_CMDS[] = {
        "curl", "wget", "ssh", "scp", "rsync", "ping", "netstat", "nc"
    };
    
    // Database
    constexpr std::string_view DB_CMDS[] = {
        "psql", "mysql", "sqlite3", "mongo", "redis-cli"
    };
    
    // System
    constexpr std::string_view SYSTEM_CMDS[] = {
        "sudo", "su", "systemctl", "service", "apt", "yum", "dnf",
        "pacman", "brew", "chmod", "chown", "kill", "ps", "top"
    };
    
    // Editors
    constexpr std::string_view EDITOR_CMDS[] = {
        "vim", "nvim", "nano", "emacs", "code", "subl", "atom"
    };
}

} // namespace sw
