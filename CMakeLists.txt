cmake_minimum_required(VERSION 3.16)
project(sw 
    VERSION 0.1.0
    DESCRIPTION "Privacy-first terminal workflow assistant"
    LANGUAGES CXX
)

# C++20 standard
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# Export compile commands for tooling
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

# Build type defaults to Release
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release)
endif()

# Compiler flags
set(CMAKE_CXX_FLAGS_DEBUG "-g -O0 -DDEBUG -fsanitize=address,undefined")
set(CMAKE_CXX_FLAGS_RELEASE "-O3 -DNDEBUG")

# Warning flags
add_compile_options(
    -Wall
    -Wextra
    -Wpedantic
    -Werror=return-type
    -Wno-unused-parameter
)

# Options
option(SW_BUILD_TESTS "Build test suite" ON)
option(SW_ENABLE_ASAN "Enable AddressSanitizer in debug builds" ON)

# Find required packages
find_package(Threads REQUIRED)

# SQLite3 - try system first, fall back to bundled
find_package(SQLite3)
if(NOT SQLite3_FOUND)
    message(STATUS "System SQLite3 not found, using bundled version")
    add_subdirectory(third_party/sqlite)
endif()

# Include directories
include_directories(${CMAKE_SOURCE_DIR}/include)
include_directories(${CMAKE_SOURCE_DIR}/third_party)

# Core library (shared between daemon and CLI)
add_library(sw_core STATIC
    src/core/database.cpp
    src/core/privacy_filter.cpp
    src/core/command_parser.cpp
    src/core/pattern_analyzer.cpp
    src/core/risk_analyzer.cpp
    src/core/config.cpp
    src/utils/string_utils.cpp
    src/utils/file_utils.cpp
    src/utils/time_utils.cpp
    src/utils/levenshtein.cpp
)

target_link_libraries(sw_core
    Threads::Threads
    ${SQLite3_LIBRARIES}
)

if(SQLite3_FOUND)
    target_include_directories(sw_core PRIVATE ${SQLite3_INCLUDE_DIRS})
endif()

# Daemon executable
add_executable(sw-daemon
    src/daemon/main.cpp
    src/daemon/daemon.cpp
    src/daemon/socket_server.cpp
    src/daemon/message_handler.cpp
    src/daemon/analysis_worker.cpp
    src/daemon/command_logger.cpp
)

target_link_libraries(sw-daemon
    sw_core
    Threads::Threads
)

# CLI executable
add_executable(sw
    src/cli/main.cpp
    src/cli/commands/suggest.cpp
    src/cli/commands/stats.cpp
    src/cli/commands/status.cpp
    src/cli/commands/guard.cpp
    src/cli/commands/config.cpp
    src/cli/commands/log.cpp
    src/cli/socket_client.cpp
    src/cli/output.cpp
)

target_link_libraries(sw
    sw_core
    Threads::Threads
)

# Tests
if(SW_BUILD_TESTS)
    enable_testing()
    
    # Download and configure GoogleTest
    include(FetchContent)
    FetchContent_Declare(
        googletest
        GIT_REPOSITORY https://github.com/google/googletest.git
        GIT_TAG v1.14.0
    )
    FetchContent_MakeAvailable(googletest)
    
    # Unit tests
    add_executable(sw_tests
        tests/unit/test_main.cpp
        tests/unit/test_privacy_filter.cpp
        tests/unit/test_command_parser.cpp
        tests/unit/test_levenshtein.cpp
        tests/unit/test_pattern_analyzer.cpp
        tests/unit/test_risk_analyzer.cpp
        tests/unit/test_database.cpp
    )
    
    target_link_libraries(sw_tests
        sw_core
        GTest::gtest
        GTest::gtest_main
        GTest::gmock
    )
    
    include(GoogleTest)
    gtest_discover_tests(sw_tests)
    
    # Integration tests
    add_executable(sw_integration_tests
        tests/integration/test_full_flow.cpp
        tests/integration/test_shell_hooks.cpp
    )
    
    target_link_libraries(sw_integration_tests
        sw_core
        GTest::gtest
        GTest::gtest_main
    )
endif()

# Installation
install(TARGETS sw sw-daemon
    RUNTIME DESTINATION bin
)

install(DIRECTORY shell/
    DESTINATION share/sw/shell
)

install(FILES schema.sql
    DESTINATION share/sw
)

# CPack configuration
set(CPACK_PACKAGE_NAME "sw")
set(CPACK_PACKAGE_VENDOR "sw-project")
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "Privacy-first terminal workflow assistant")
set(CPACK_PACKAGE_VERSION_MAJOR ${PROJECT_VERSION_MAJOR})
set(CPACK_PACKAGE_VERSION_MINOR ${PROJECT_VERSION_MINOR})
set(CPACK_PACKAGE_VERSION_PATCH ${PROJECT_VERSION_PATCH})
set(CPACK_GENERATOR "TGZ;DEB")
include(CPack)
