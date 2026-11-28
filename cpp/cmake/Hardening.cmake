# SPDX-License-Identifier: Apache-2.0
include(CheckCXXCompilerFlag)
option(BUNNYPAD_SANITIZERS "Enable Linux address and undefined behaviour sanitizers" OFF)
function(bunnypad_harden target)
    if(MSVC)
        target_compile_options(${target} PRIVATE /GS)
        set_property(TARGET ${target} APPEND_STRING PROPERTY LINK_FLAGS " /DYNAMICBASE /NXCOMPAT")
    elseif(CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
        check_cxx_compiler_flag("-fstack-protector-strong" BP_STACK_STRONG)
        if(BP_STACK_STRONG)
            target_compile_options(${target} PRIVATE -fstack-protector-strong)
        else()
            check_cxx_compiler_flag("-fstack-protector" BP_STACK)
            if(BP_STACK)
                target_compile_options(${target} PRIVATE -fstack-protector)
            endif()
        endif()
        target_compile_definitions(${target} PRIVATE "$<$<CONFIG:Debug>:_GLIBCXX_ASSERTIONS>")
        if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
            target_compile_definitions(${target} PRIVATE "$<$<NOT:$<CONFIG:Debug>>:_FORTIFY_SOURCE=2>")
            set_property(TARGET ${target} PROPERTY POSITION_INDEPENDENT_CODE ON)
            # Qt built with -reduce-relocations requires -fPIC even for PIE executables.
            target_compile_options(${target} PRIVATE -fPIC)
            get_target_property(kind ${target} TYPE)
            if(NOT kind STREQUAL "STATIC_LIBRARY")
                set_property(TARGET ${target} APPEND_STRING PROPERTY LINK_FLAGS " -Wl,-z,relro,-z,now,-z,noexecstack")
                if(kind STREQUAL "EXECUTABLE")
                    set_property(TARGET ${target} APPEND_STRING PROPERTY LINK_FLAGS " -pie")
                endif()
            endif()
            if(BUNNYPAD_SANITIZERS)
                target_compile_options(${target} PRIVATE -fsanitize=address,undefined -fno-omit-frame-pointer)
                set_property(TARGET ${target} APPEND_STRING PROPERTY LINK_FLAGS " -fsanitize=address,undefined")
            endif()
        elseif(MINGW)
            # Compiler probes also link, so unsupported binutils options are not assumed.
            check_cxx_compiler_flag("-Wl,--dynamicbase" BP_DYNAMICBASE)
            check_cxx_compiler_flag("-Wl,--nxcompat" BP_NXCOMPAT)
            if(BP_DYNAMICBASE)
                set_property(TARGET ${target} APPEND_STRING PROPERTY LINK_FLAGS " -Wl,--dynamicbase")
            endif()
            if(BP_NXCOMPAT)
                set_property(TARGET ${target} APPEND_STRING PROPERTY LINK_FLAGS " -Wl,--nxcompat")
            endif()
            if(CMAKE_SIZEOF_VOID_P EQUAL 8 AND NOT BUNNYPAD_QT STREQUAL "LEGACY")
                check_cxx_compiler_flag("-Wl,--high-entropy-va" BP_HIGH_ENTROPY)
                if(BP_HIGH_ENTROPY)
                    set_property(TARGET ${target} APPEND_STRING PROPERTY LINK_FLAGS " -Wl,--high-entropy-va")
                endif()
            endif()
        endif()
    endif()
endfunction()
# This list includes static objects and the sample module, not only executables.
foreach(target
    bunnypad
    bunnypad_bench
    bunnypad_core
    bunnypad_sample
    bnucode_interpreter
    bunnypad_bnucode
    bnucode_tests
    core_tests
    ui_tests
    fixture_bad_version
    fixture_bad_actions
    fixture_null_result
)
    bunnypad_harden(${target})
endforeach()
