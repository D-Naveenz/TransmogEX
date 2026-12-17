cmake_minimum_required(VERSION 4.2)

# Apply embedded debug information to the compiler probe as well as the targets.
set(CMAKE_MSVC_DEBUG_INFORMATION_FORMAT "$<$<CONFIG:Debug,RelWithDebInfo>:Embedded>")
project(TransmogEX VERSION 0.2.0 LANGUAGES CXX)

set(TRANSMOGEX_ALPHA_NUMBER 1)
set(TRANSMOGEX_RELEASE_VERSION "${PROJECT_VERSION}")
if(TRANSMOGEX_ALPHA_NUMBER GREATER 0)
  string(APPEND TRANSMOGEX_RELEASE_VERSION "-alpha.${TRANSMOGEX_ALPHA_NUMBER}")
endif()
file(GENERATE OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/TransmogEX-version.txt"
  CONTENT "${TRANSMOGEX_RELEASE_VERSION}\n")

if(NOT WIN32 OR NOT CMAKE_CXX_COMPILER_ID STREQUAL "MSVC" OR NOT CMAKE_CXX_COMPILER_ARCHITECTURE_ID STREQUAL "x64")
  message(FATAL_ERROR "TransmogEX requires Windows x64 and MSVC. Use a Windows x64 preset.")
endif()

if(CMAKE_CXX_COMPILER_VERSION VERSION_LESS 19.52)
  message(FATAL_ERROR "TransmogEX requires MSVC Build Tools 14.52 (compiler 19.52) or newer for production C++23.")
endif()

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
# Some CMake versions map MSVC C++23 to the draft language mode.
if(CMAKE_CXX23_STANDARD_COMPILE_OPTION STREQUAL "-std:c++latest")
  set(CMAKE_CXX23_STANDARD_COMPILE_OPTION "-std:c++23")
endif()
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

set(sdk_dir "${CMAKE_CURRENT_SOURCE_DIR}/vendor/RED4ext.SDK")
if(NOT EXISTS "${sdk_dir}/CMakeLists.txt")
  message(FATAL_ERROR "RED4ext.SDK is missing. Run git submodule update --init --recursive.")
endif()

set(RED4EXT_HEADER_ONLY OFF)
add_subdirectory("${sdk_dir}" EXCLUDE_FROM_ALL)

include(CTest)
add_subdirectory(native)

install(DIRECTORY scripts/cet/
  DESTINATION bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX
  CONFIGURATIONS Release FILES_MATCHING PATTERN "*.lua")
install(FILES input/TransmogEX.xml DESTINATION r6/input CONFIGURATIONS Release)

if(BUILD_TESTING)
  find_program(TRANSMOGEX_LUA NAMES lua lua5.4 luajit)
  if(TRANSMOGEX_LUA)
    add_test(NAME transmogex.clothing
      COMMAND "${TRANSMOGEX_LUA}" "${CMAKE_CURRENT_SOURCE_DIR}/tests/cet/clothing.lua")
    add_test(NAME transmogex.presets
      COMMAND "${TRANSMOGEX_LUA}" "${CMAKE_CURRENT_SOURCE_DIR}/tests/cet/presets.lua")
    set_tests_properties(transmogex.clothing transmogex.presets
      PROPERTIES WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")
  endif()
endif()
