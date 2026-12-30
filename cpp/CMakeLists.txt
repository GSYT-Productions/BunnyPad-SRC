cmake_minimum_required(VERSION 3.1...3.31)
project(BunnyPad CXX)

# Toolkit and common build setup.
include(cmake/Variants.cmake)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
include_directories(.)

# Portable document and plugin-inspection core.
add_library(bunnypad_core STATIC
    core.cpp
    scanner.cpp
)
target_link_libraries(bunnypad_core PUBLIC
    ${BUNNYPAD_QT_PACKAGE}::Core
)
if(BUNNYPAD_QT STREQUAL "6")
    target_link_libraries(bunnypad_core PUBLIC Qt6::Core5Compat)
endif()

if(WIN32)
    # Owner-only recovery DACL creation uses XP-era token/security APIs.
    target_link_libraries(bunnypad_core PUBLIC advapi32)
endif()

# Sources shared by the application, GUI tests and benchmark executable.
set(BUNNYPAD_GUI_SOURCES
    editor.cpp
    highlighter.cpp
    builtin_languages.cpp
    resources.qrc
    window.cpp
)
set(BUNNYPAD_GUI_LIBRARIES
    ${BUNNYPAD_QT_PACKAGE}::PrintSupport
    ${BUNNYPAD_QT_PACKAGE}::Widgets
    bunnypad_core
)

# Desktop application.
add_executable(bunnypad WIN32
    main.cpp
    ${BUNNYPAD_GUI_SOURCES}
)
target_link_libraries(bunnypad ${BUNNYPAD_GUI_LIBRARIES})
bunnypad_configure_edition(bunnypad)
bunnypad_configure_windows(bunnypad)

# Opt-in sample native plugin.
add_library(bunnypad_sample MODULE
    sample/sample.cpp
)
target_link_libraries(bunnypad_sample ${BUNNYPAD_QT_PACKAGE}::Widgets)
set_target_properties(bunnypad_sample PROPERTIES
    LIBRARY_OUTPUT_DIRECTORY "plugins"
)

# Official example language plugin, never linked into the application.
add_library(bnucode_interpreter STATIC plugins/bnucode/interpreter.cpp)
set_target_properties(bnucode_interpreter PROPERTIES POSITION_INDEPENDENT_CODE ON)
target_link_libraries(bnucode_interpreter PUBLIC ${BUNNYPAD_QT_PACKAGE}::Core)
add_library(bunnypad_bnucode MODULE
    plugins/bnucode/bnucode.cpp
    plugins/bnucode/bnucode.qrc
)
target_link_libraries(bunnypad_bnucode
    bnucode_interpreter ${BUNNYPAD_QT_PACKAGE}::Widgets
)
set_target_properties(bunnypad_bnucode PROPERTIES LIBRARY_OUTPUT_DIRECTORY "plugins")

# Core and GUI regression tests.
enable_testing()
add_executable(core_tests
    tests.cpp
)
target_link_libraries(core_tests
    bunnypad_core
    ${BUNNYPAD_QT_PACKAGE}::Test
)
target_compile_definitions(core_tests PRIVATE BP_CPP_DIR="${CMAKE_CURRENT_SOURCE_DIR}")
add_test(NAME core COMMAND core_tests)
add_executable(bnucode_tests plugins/bnucode/tests.cpp)
target_link_libraries(bnucode_tests bnucode_interpreter ${BUNNYPAD_QT_PACKAGE}::Test)
target_compile_definitions(bnucode_tests PRIVATE BNU_EXAMPLES_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../examples/bnucode")
add_test(NAME bnucode COMMAND bnucode_tests)


add_executable(ui_tests
    ui_tests.cpp
    ${BUNNYPAD_GUI_SOURCES}
)
target_link_libraries(ui_tests
    ${BUNNYPAD_GUI_LIBRARIES}
    ${BUNNYPAD_QT_PACKAGE}::Test
)
add_dependencies(ui_tests bunnypad_sample bunnypad_bnucode)
bunnypad_configure_edition(ui_tests)
add_test(NAME ui COMMAND ui_tests)
set_tests_properties(ui PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")

# Deliberately broken native fixtures are kept out of the user plugin directory.
foreach(kind bad_version bad_actions null_result)
    add_library(fixture_${kind} MODULE EXCLUDE_FROM_ALL test-fixtures/plugin.cpp)
    target_link_libraries(fixture_${kind} ${BUNNYPAD_QT_PACKAGE}::Core)
    set_target_properties(fixture_${kind} PROPERTIES LIBRARY_OUTPUT_DIRECTORY "test-fixtures")
    add_dependencies(ui_tests fixture_${kind})
endforeach()
target_compile_definitions(fixture_bad_version PRIVATE FIXTURE_BAD_VERSION)
target_compile_definitions(fixture_bad_actions PRIVATE FIXTURE_BAD_ACTIONS)

# Native end-to-end benchmark using the same editor implementation.
add_executable(bunnypad_bench
    bench_native.cpp
    ${BUNNYPAD_GUI_SOURCES}
)
target_link_libraries(bunnypad_bench ${BUNNYPAD_GUI_LIBRARIES})
bunnypad_configure_edition(bunnypad_bench)

# Apply compiler/linker protections after all targets have been declared.
include(cmake/Hardening.cmake)

# Optional standalone hostile-input fuzz harnesses.
include(cmake/Fuzzing.cmake)
