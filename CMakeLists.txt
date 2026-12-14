cmake_minimum_required(VERSION 4.2)

project(TransmogEX VERSION 0.1.0 LANGUAGES CXX)

if(NOT WIN32 OR NOT MSVC OR NOT CMAKE_VS_PLATFORM_NAME STREQUAL "x64")
  message(FATAL_ERROR "TransmogEX requires Windows x64 and MSVC. Use the windows-x64 preset.")
endif()

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

set(sdk_dir "${CMAKE_CURRENT_SOURCE_DIR}/vendor/RED4ext.SDK")
if(NOT EXISTS "${sdk_dir}/CMakeLists.txt")
  message(FATAL_ERROR "RED4ext.SDK is missing. Run git submodule update --init --recursive.")
endif()

set(RED4EXT_HEADER_ONLY OFF)
add_subdirectory("${sdk_dir}" EXCLUDE_FROM_ALL)

include(CTest)
add_subdirectory(native)
