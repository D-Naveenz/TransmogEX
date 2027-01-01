# Cargo's RED4ext binding builds its SDK and static bridge through CMake.
set(CMAKE_CXX_STANDARD 23 CACHE STRING "C++ standard used by RED4ext")
set(CMAKE_CXX_STANDARD_REQUIRED ON CACHE BOOL "Require the selected C++ standard")
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded" CACHE STRING "Static MSVC CRT used by Cargo DLLs")
set(CMAKE_POLICY_DEFAULT_CMP0141 NEW CACHE STRING "Enable explicit MSVC debug information format")
set(CMAKE_MSVC_DEBUG_INFORMATION_FORMAT "Embedded" CACHE STRING "Avoid shared compiler PDBs")
set(CMAKE_CXX_FLAGS_DEBUG "/Z7 /Ob0 /Od /RTC1" CACHE STRING "Embedded symbols for compiler probes" FORCE)
set(CMAKE_USER_MAKE_RULES_OVERRIDE_CXX "${CMAKE_CURRENT_LIST_DIR}/msvc-language.cmake")
