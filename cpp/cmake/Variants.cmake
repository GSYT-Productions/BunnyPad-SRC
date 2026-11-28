# SPDX-License-Identifier: Apache-2.0
# Select a toolkit without requiring newer CMake features than the Legacy build.
set(BUNNYPAD_QT "AUTO" CACHE STRING "AUTO, 6, 5, or LEGACY")
set_property(CACHE BUNNYPAD_QT PROPERTY STRINGS AUTO 6 5 LEGACY)

if(BUNNYPAD_QT STREQUAL "AUTO")
    find_package(Qt6 QUIET COMPONENTS
        Core
        Core5Compat
        PrintSupport
        Test
        Widgets
    )
    if(Qt6_FOUND)
        set(BUNNYPAD_QT "6")
    else()
        set(BUNNYPAD_QT "5")
    endif()
endif()

if(BUNNYPAD_QT STREQUAL "6")
    set(CMAKE_CXX_STANDARD 17)
    find_package(Qt6 REQUIRED COMPONENTS
        Core
        Core5Compat
        PrintSupport
        Test
        Widgets
    )
    set(BUNNYPAD_QT_PACKAGE Qt6)
elseif(BUNNYPAD_QT STREQUAL "5" OR BUNNYPAD_QT STREQUAL "LEGACY")
    set(CMAKE_CXX_STANDARD 11)
    find_package(Qt5 5.6 REQUIRED COMPONENTS
        Core
        PrintSupport
        Test
        Widgets
    )
    if(BUNNYPAD_QT STREQUAL "5" AND Qt5Core_VERSION VERSION_LESS "5.15")
        message(FATAL_ERROR "Use LEGACY for Qt 5.6; regular Qt5 edition requires 5.15")
    endif()
    set(BUNNYPAD_QT_PACKAGE Qt5)
else()
    message(FATAL_ERROR "BUNNYPAD_QT must be AUTO, 6, 5 or LEGACY")
endif()

set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Keep executable-only platform requirements in one place.
function(bunnypad_configure_edition target)
    if(BUNNYPAD_QT STREQUAL "LEGACY")
        target_compile_definitions(${target} PRIVATE BUNNYPAD_LEGACY_EDITION)
    endif()
endfunction()

function(bunnypad_configure_windows target)
    if(WIN32)
        target_compile_definitions(${target} PRIVATE
            WINVER=0x0501
            _WIN32_WINNT=0x0501
        )
        if(MINGW AND BUNNYPAD_QT STREQUAL "LEGACY")
            set_property(TARGET ${target} APPEND_STRING PROPERTY LINK_FLAGS
                " -Wl,--major-subsystem-version,5,--minor-subsystem-version,1"
            )
        endif()
    endif()
endfunction()
