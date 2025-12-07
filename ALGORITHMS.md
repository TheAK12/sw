# Learning Algorithms and Pattern Detection

## Overview

The learning system operates in three modes:
1. **Real-time**: Command logging and immediate risk assessment
2. **Near-time**: Typo detection after each command (within session)
3. **Background**: Pattern analysis, alias detection, statistics aggregation

## 1. Alias Candidate Detection

### Algorithm: Frequent Long Command Detection

```
ALGORITHM: DetectAliasCandidates

INPUT: 
  - command_history: List of recent commands (last 30 days)
  - min_frequency: Minimum occurrences (default: 5)
  - min_length: Minimum command length (default: 15 chars)
  - similarity_threshold: For grouping variants (default: 0.85)

OUTPUT:
  - alias_candidates: List of (template, suggested_alias, score)

PROCEDURE:

1. NORMALIZE AND GROUP
   ────────────────────
   normalized_commands = {}
   
   FOR each command IN command_history:
       template = extract_template(command)
       // e.g., "git commit -m 'fix bug'" → "git commit -m {MSG}"
       
       IF template NOT IN normalized_commands:
           normalized_commands[template] = {
               count: 0,
               examples: [],
               total_chars: 0,
               success_rate: 0
           }
       
       normalized_commands[template].count += 1
       normalized_commands[template].examples.append(command)
       normalized_commands[template].total_chars += len(command)

2. FILTER CANDIDATES
   ──────────────────
   candidates = []
   
   FOR each (template, stats) IN normalized_commands:
       IF stats.count >= min_frequency AND len(template) >= min_length:
           // Check it's not already an alias
           IF NOT is_existing_alias(template):
               candidates.append({
                   template: template,
                   count: stats.count,
                   avg_length: stats.total_chars / stats.count,
                   success_rate: stats.success_rate
               })

3. CLUSTER SIMILAR COMMANDS
   ─────────────────────────
   // Group commands that are similar (to avoid duplicate suggestions)
   clusters = []
   
   FOR each candidate IN candidates:
       matched = FALSE
       FOR each cluster IN clusters:
           IF similarity(candidate.template, cluster.representative) > similarity_threshold:
               cluster.members.append(candidate)
               // Keep the most frequent as representative
               IF candidate.count > cluster.representative.count:
                   cluster.representative = candidate
               matched = TRUE
               BREAK
       
       IF NOT matched:
           clusters.append({
               representative: candidate,
               members: [candidate]
           })

4. SCORE AND RANK
   ───────────────
   scored_candidates = []
   
   FOR each cluster IN clusters:
       candidate = cluster.representative
       
       // Calculate component scores (all normalized 0-1)
       freq_score = normalize(candidate.count, min=5, max=100)
       length_score = normalize(candidate.avg_length, min=15, max=80)
       success_score = candidate.success_rate
       
       // Bonus for C++ development commands
       dev_bonus = 0
       IF matches_cpp_pattern(candidate.template):
           dev_bonus = 0.15
       
       // Combined score
       overall_score = (
           0.35 * freq_score +
           0.30 * length_score +
           0.20 * success_score +
           0.15 + dev_bonus
       )
       
       // Generate alias name
       suggested_alias = generate_alias_name(candidate.template)
       
       scored_candidates.append({
           template: candidate.template,
           suggested_alias: suggested_alias,
           score: overall_score,
           keystroke_savings: candidate.count * (candidate.avg_length - len(suggested_alias))
       })

5. RETURN TOP CANDIDATES
   ──────────────────────
   RETURN sorted(scored_candidates, by=score, descending=TRUE)[:20]


FUNCTION extract_template(command):
    // Replace variable parts with placeholders
    template = command
    
    // File paths → {PATH}
    template = regex_replace(template, r'[./\w]+\.(cpp|h|hpp|c|cc|o|a|so)', '{FILE}')
    
    // Quoted strings → {MSG} or {STRING}
    template = regex_replace(template, r'"[^"]*"', '{STRING}')
    template = regex_replace(template, r"'[^']*'", '{STRING}')
    
    // Numbers → {NUM}
    template = regex_replace(template, r'\b\d+\b', '{NUM}')
    
    // Branch names after git commands → {BRANCH}
    template = regex_replace(template, r'(git\s+(checkout|branch|merge|rebase)\s+)(\S+)', r'\1{BRANCH}')
    
    RETURN template


FUNCTION generate_alias_name(template):
    // Extract base command
    parts = template.split()
    base = parts[0]
    
    // Common abbreviations
    IF template starts with "git commit":
        RETURN "gc" + first_letter_of_each_flag(template)
    IF template starts with "git push":
        RETURN "gp" + modifier_suffix(template)
    IF template starts with "cmake":
        RETURN "cm" + build_type_suffix(template)
    IF template starts with "make":
        RETURN "mk" + target_suffix(template)
    
    // Default: first letters of first 2-3 words
    RETURN abbreviate(parts[:3])
```

### Alias Generation Patterns for C++ Workflows

```
COMMAND PATTERN                          → SUGGESTED ALIAS
─────────────────────────────────────────────────────────────
cmake -B build -DCMAKE_BUILD_TYPE=Debug  → cmbd
cmake -B build -DCMAKE_BUILD_TYPE=Release → cmbr
cmake --build build                      → cmb
cmake --build build --target test        → cmbt
make -j$(nproc)                          → mkj
make clean && make -j$(nproc)            → mkcj
g++ -std=c++20 -Wall -Wextra            → gpp20
clang++ -std=c++20 -Wall -Wextra        → clpp20
./build/bin/test                         → rtest
git commit -m {MSG}                      → gcm
git push origin {BRANCH}                 → gpo
git pull --rebase                        → gpr
git status                               → gs (if not taken)
git diff --staged                        → gds
```

---

## 2. Typo Detection Algorithm

### Algorithm: Sequential Command Typo Detection

```
ALGORITHM: DetectTypoPatterns

INPUT:
  - session_commands: Commands from current session in order
  - max_time_gap_ms: Maximum time between typo and correction (default: 30000)
  - max_edit_distance: Maximum Levenshtein distance (default: 3)
  - min_similarity: Minimum similarity score (default: 0.7)

OUTPUT:
  - typo_patterns: List of (typo, correction, confidence)

PROCEDURE:

1. IDENTIFY FAILED COMMANDS
   ─────────────────────────
   failed_commands = []
   
   FOR i, cmd IN enumerate(session_commands):
       IF cmd.exit_code != 0 AND is_likely_typo_error(cmd):
           failed_commands.append({
               index: i,
               command: cmd.raw_command,
               timestamp: cmd.executed_at,
               error_type: classify_error(cmd)
           })


2. FIND POTENTIAL CORRECTIONS
   ──────────────────────────
   typo_pairs = []
   
   FOR each failed IN failed_commands:
       // Look at subsequent commands within time window
       FOR j IN range(failed.index + 1, min(failed.index + 5, len(session_commands))):
           next_cmd = session_commands[j]
           time_gap = next_cmd.executed_at - failed.timestamp
           
           IF time_gap > max_time_gap_ms:
               BREAK
           
           IF next_cmd.exit_code == 0:
               // Calculate similarity
               edit_dist = levenshtein_distance(failed.command, next_cmd.raw_command)
               max_len = max(len(failed.command), len(next_cmd.raw_command))
               similarity = 1 - (edit_dist / max_len)
               
               IF edit_dist <= max_edit_distance AND similarity >= min_similarity:
                   typo_pairs.append({
                       typo: failed.command,
                       correction: next_cmd.raw_command,
                       edit_distance: edit_dist,
                       similarity: similarity,
                       time_gap: time_gap
                   })
                   BREAK  // Found correction, move to next failed command


3. CALCULATE CONFIDENCE SCORES
   ────────────────────────────
   FOR each pair IN typo_pairs:
       // Base confidence from similarity
       conf = pair.similarity
       
       // Boost if quick correction (< 5 seconds)
       IF pair.time_gap < 5000:
           conf *= 1.2
       
       // Boost if same base command
       IF extract_base_command(pair.typo) == extract_base_command(pair.correction):
           conf *= 1.15
       
       // Reduce if edit distance is high
       IF pair.edit_distance > 2:
           conf *= 0.9
       
       // Check against known typo patterns
       IF matches_common_typo_pattern(pair.typo, pair.correction):
           conf *= 1.25
       
       pair.confidence = min(conf, 1.0)


4. AGGREGATE AND DEDUPLICATE
   ──────────────────────────
   // Merge with existing patterns in database
   FOR each pair IN typo_pairs:
       existing = db.find_typo_pattern(pair.typo, pair.correction)
       
       IF existing:
           existing.occurrence_count += 1
           existing.last_seen_at = now()
           // Update confidence with exponential moving average
           existing.confidence_score = 0.7 * existing.confidence_score + 0.3 * pair.confidence
       ELSE:
           db.insert_typo_pattern(pair)

   RETURN typo_pairs


FUNCTION is_likely_typo_error(cmd):
    // Check if the error suggests a typo vs other failure
    error_indicators = [
        "command not found",
        "No such file or directory",
        "unknown option",
        "invalid option",
        "unrecognized command"
    ]
    // Note: We don't store stderr, but exit code + command pattern helps
    RETURN cmd.exit_code IN [1, 2, 127] OR  // Common error codes
           starts_with_valid_command_prefix(cmd)


FUNCTION matches_common_typo_pattern(typo, correction):
    common_patterns = [
        // Transposed characters
        (r'(\w)(\w)', r'\2\1'),
        // Missing character
        (r'(\w)\1', r'\1'),
        // Extra character
        (r'(\w)', r'\1\1'),
        // Common substitutions: i↔o, e↔r, etc.
    ]
    FOR pattern IN common_patterns:
        IF applying pattern to typo produces correction:
            RETURN TRUE
    RETURN FALSE


FUNCTION levenshtein_distance(s1, s2):
    // Standard dynamic programming implementation
    m, n = len(s1), len(s2)
    dp = matrix(m+1, n+1)
    
    FOR i IN 0..m: dp[i][0] = i
    FOR j IN 0..n: dp[0][j] = j
    
    FOR i IN 1..m:
        FOR j IN 1..n:
            IF s1[i-1] == s2[j-1]:
                dp[i][j] = dp[i-1][j-1]
            ELSE:
                dp[i][j] = 1 + min(
                    dp[i-1][j],    // deletion
                    dp[i][j-1],    // insertion
                    dp[i-1][j-1]   // substitution
                )
    
    RETURN dp[m][n]
```

### Common Typo Patterns to Detect

```
TYPO              → CORRECTION         CATEGORY
───────────────────────────────────────────────────
gti               → git               transposition
sl                → ls                transposition
cd..              → cd ..             missing space
mkae              → make              transposition
grpe              → grep              transposition
pyhton            → python            transposition
npm insatll       → npm install       transposition
gut status        → git status        adjacent key
git comit         → git commit        missing letter
git psuh          → git push          transposition
claer             → clear             transposition
cta               → cat               transposition
```

---

## 3. Risk Assessment Algorithm

### Algorithm: Command Risk Scoring

```
ALGORITHM: AssessCommandRisk

INPUT:
  - command: Raw command string
  - context: {working_directory, project_type, git_status}

OUTPUT:
  - risk_assessment: {level, reasons, alternatives, requires_confirmation}

PROCEDURE:

1. PATTERN MATCHING
   ─────────────────
   matched_patterns = []
   
   FOR each pattern IN risky_patterns_db:
       IF regex_match(pattern.pattern, command):
           matched_patterns.append(pattern)
   
   IF matched_patterns is empty:
       RETURN {level: 0, reasons: [], alternatives: [], requires_confirmation: FALSE}


2. CONTEXT-AWARE RISK ADJUSTMENT
   ──────────────────────────────
   base_risk = max(p.risk_level FOR p IN matched_patterns)
   adjusted_risk = base_risk
   reasons = []
   
   // Increase risk in production-like contexts
   IF "prod" IN context.working_directory.lower() OR
      "production" IN context.working_directory.lower():
       adjusted_risk = min(adjusted_risk + 1, 4)
       reasons.append("Detected production environment")
   
   // Increase risk if uncommitted changes
   IF context.git_status.has_uncommitted_changes AND
      command matches git_destructive_pattern:
       adjusted_risk = min(adjusted_risk + 1, 4)
       reasons.append("Uncommitted changes detected")
   
   // Decrease risk in test/sandbox directories
   IF "test" IN context.working_directory.lower() OR
      "sandbox" IN context.working_directory.lower():
       adjusted_risk = max(adjusted_risk - 1, 1)
       reasons.append("Test/sandbox environment detected")


3. BUILD ASSESSMENT
   ─────────────────
   alternatives = []
   FOR each pattern IN matched_patterns:
       IF pattern.safer_alternative:
           alternatives.append({
               original: extract_matched_portion(command, pattern),
               suggested: pattern.safer_alternative,
               reason: pattern.description
           })
       reasons.append(pattern.description)
   
   RETURN {
       level: adjusted_risk,
       reasons: deduplicate(reasons),
       alternatives: alternatives,
       requires_confirmation: adjusted_risk >= 2,
       matched_patterns: [p.id FOR p IN matched_patterns]
   }


FUNCTION extract_matched_portion(command, pattern):
    match = regex_search(pattern.pattern, command)
    RETURN match.group(0) IF match ELSE command
```

### Risk Level Definitions

```
LEVEL  NAME       CONFIRMATION  EXAMPLES
──────────────────────────────────────────────────────────────
0      Safe       No            ls, pwd, echo, cat
1      Low        No            rm file.txt, chmod 644
2      Medium     Yes           rm -rf dir/, git reset --hard
3      High       Yes + reason  git push -f, DROP TABLE
4      Critical   Yes + type    rm -rf /, dd of=/dev/sda, fork bomb
```

---

## 4. Core Learning Loop

### Background Analysis Scheduler

```
ALGORITHM: BackgroundAnalysisLoop

RUNS: Every 5 minutes when idle, or after 100 new commands

PROCEDURE:

1. CHECK FOR IDLE
   ───────────────
   last_command_time = db.get_last_command_timestamp()
   
   IF (now() - last_command_time) < IDLE_THRESHOLD_MS:
       // User is active, defer analysis
       schedule_retry(in: 60 seconds)
       RETURN


2. ANALYZE RECENT COMMANDS
   ────────────────────────
   unanalyzed = db.get_unanalyzed_commands(limit: 500)
   
   FOR each command IN unanalyzed:
       // Extract and update template
       template = extract_template(command.raw_command)
       template_id = db.upsert_template(template, command)
       db.link_command_to_template(command.id, template_id)
       
       // Check for typo patterns within session
       IF command.exit_code != 0:
           analyze_potential_typo(command)
       
       command.analyzed = TRUE
       db.update(command)


3. RECALCULATE ALIAS SCORES
   ─────────────────────────
   templates = db.get_templates_needing_score_update()
   
   FOR each template IN templates:
       score = calculate_alias_potential_score(template)
       template.alias_potential_score = score
       
       IF score > SUGGESTION_THRESHOLD AND NOT template.suggested_alias:
           template.suggested_alias = generate_alias_name(template.template)
           
           // Create suggestion if doesn't exist
           IF NOT db.alias_suggestion_exists(template.id):
               db.create_alias_suggestion({
                   template_id: template.id,
                   original_command: template.template,
                   suggested_alias: template.suggested_alias,
                   frequency_score: template.total_uses / 100,
                   length_savings_score: len(template.template) / 80,
                   overall_score: score
               })
       
       db.update(template)


4. AGGREGATE DAILY STATISTICS
   ───────────────────────────
   today = date.today()
   
   IF NOT db.daily_stats_exists(today):
       stats = db.calculate_daily_stats(today)
       db.insert_daily_stats(stats)


5. CLEANUP OLD DATA
   ─────────────────
   // Remove detailed command data older than retention period
   retention_days = config.get('retention_days', 90)
   cutoff = now() - (retention_days * 24 * 60 * 60 * 1000)
   
   // Keep aggregated stats, remove raw commands
   db.archive_old_commands(before: cutoff)


6. VACUUM DATABASE
   ────────────────
   IF day_of_week() == SUNDAY AND hour() == 3:
       db.execute("VACUUM")


FUNCTION calculate_alias_potential_score(template):
    // Weights for scoring components
    W_FREQ = 0.35
    W_LENGTH = 0.30
    W_SUCCESS = 0.20
    W_RECENCY = 0.15
    
    freq_score = min(template.total_uses / 50, 1.0)
    length_score = min((len(template.template) - 10) / 50, 1.0)
    success_score = template.successful_uses / max(template.total_uses, 1)
    
    days_since_last = (now() - template.last_seen_at) / (24 * 60 * 60 * 1000)
    recency_score = max(1 - (days_since_last / 30), 0)
    
    RETURN (W_FREQ * freq_score + 
            W_LENGTH * length_score + 
            W_SUCCESS * success_score + 
            W_RECENCY * recency_score)
```

### Incremental Learning Updates

```
ALGORITHM: OnCommandReceived

INPUT: command_event from shell hook

PROCEDURE:

1. IMMEDIATE PROCESSING
   ─────────────────────
   // This happens synchronously on the hot path
   
   // Privacy filter
   sanitized = privacy_filter(command_event.raw_command)
   
   // Quick risk check (cached patterns)
   risk = quick_risk_check(sanitized)
   
   IF risk.requires_confirmation AND guard_mode_enabled:
       RETURN {action: 'confirm', risk: risk}


2. ASYNC LOGGING
   ──────────────
   // Fire and forget - don't block shell
   async {
       normalized = extract_template(sanitized)
       command_hash = hash(normalized)
       
       // Detect project
       project_id = detect_or_create_project(command_event.working_directory)
       
       // Insert command
       command_id = db.insert_command({
           raw_command: sanitized,
           normalized_command: normalized,
           command_hash: command_hash,
           session_id: command_event.session_id,
           project_id: project_id,
           working_directory: command_event.working_directory,
           executed_at: command_event.timestamp,
           exit_code: command_event.exit_code,
           command_type: classify_command(sanitized),
           risk_level: risk.level
       })
       
       // Quick typo check against recent failures
       IF command_event.exit_code == 0:
           check_if_corrects_recent_typo(command_id, sanitized)
       
       // Update in-memory caches
       update_hot_caches(command_id, normalized)
   }

   RETURN {action: 'proceed'}
```

---

## 5. Privacy Filter Implementation

```
ALGORITHM: PrivacyFilter

INPUT: raw_command string
OUTPUT: sanitized command string

PROCEDURE:

1. REDACT KNOWN SENSITIVE PATTERNS
   ────────────────────────────────
   sanitized = raw_command
   
   // API keys and tokens (common patterns)
   patterns = [
       (r'(api[_-]?key|apikey|token|secret|password|passwd|pwd)\s*[=:]\s*\S+', r'\1=[REDACTED]'),
       (r'(Bearer|Basic)\s+[A-Za-z0-9+/=]+', r'\1 [REDACTED]'),
       (r'ghp_[A-Za-z0-9]{36}', '[GITHUB_TOKEN]'),
       (r'sk-[A-Za-z0-9]{48}', '[OPENAI_KEY]'),
       (r'AKIA[A-Z0-9]{16}', '[AWS_KEY]'),
   ]
   
   FOR (pattern, replacement) IN patterns:
       sanitized = regex_replace(sanitized, pattern, replacement, case_insensitive=TRUE)


2. REDACT INLINE ENVIRONMENT VARIABLES
   ────────────────────────────────────
   // Match VAR=value command patterns, redact the value
   sanitized = regex_replace(
       sanitized,
       r'([A-Z_][A-Z0-9_]*)=(\S+)(\s)',
       r'\1=[VALUE]\3'
   )


3. REDACT SENSITIVE FLAGS
   ───────────────────────
   sensitive_flags = ['-p', '--password', '--token', '--secret', '--key']
   
   FOR flag IN sensitive_flags:
       // Redact the value after the flag
       sanitized = regex_replace(
           sanitized,
           rf'{flag}\s+\S+',
           f'{flag} [REDACTED]'
       )
       sanitized = regex_replace(
           sanitized,
           rf'{flag}=\S+',
           f'{flag}=[REDACTED]'
       )


4. APPLY USER-DEFINED PATTERNS
   ────────────────────────────
   FOR pattern IN config.custom_redact_patterns:
       sanitized = regex_replace(sanitized, pattern, '[CUSTOM_REDACTED]')


5. VALIDATE NO SECRETS LEAKED
   ───────────────────────────
   // Final check for common secret patterns
   IF contains_high_entropy_string(sanitized, min_length=20):
       log_warning("Potential secret detected, extra redaction applied")
       sanitized = redact_high_entropy_segments(sanitized)
   
   RETURN sanitized


FUNCTION contains_high_entropy_string(s, min_length):
    // Shannon entropy check for random-looking strings
    FOR match IN regex_findall(r'[A-Za-z0-9+/]{20,}', s):
        entropy = calculate_shannon_entropy(match)
        IF entropy > 4.5:  // High entropy threshold
            RETURN TRUE
    RETURN FALSE
```
