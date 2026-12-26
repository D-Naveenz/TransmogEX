cmake_minimum_required(VERSION 4.2)

# Apply embedded debug information to the compiler probe as well as the targets.
set(CMAKE_MSVC_DEBUG_INFORMATION_FORMAT "$<$<CONFIG:Debug,Release,RelWithDebInfo>:Embedded>")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION")
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" TRANSMOGEX_RELEASE_VERSION)
string(STRIP "${TRANSMOGEX_RELEASE_VERSION}" TRANSMOGEX_RELEASE_VERSION)
if(NOT TRANSMOGEX_RELEASE_VERSION MATCHES "^((0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*))(-alpha[.]([1-9][0-9]*))?$")
  message(FATAL_ERROR "VERSION must be MAJOR.MINOR.PATCH or MAJOR.MINOR.PATCH-alpha.NUMBER.")
endif()
set(transmogex_core_version "${CMAKE_MATCH_1}")
set(TRANSMOGEX_ALPHA_NUMBER 0)
if(NOT "${CMAKE_MATCH_6}" STREQUAL "")
  set(TRANSMOGEX_ALPHA_NUMBER "${CMAKE_MATCH_6}")
endif()
project(TransmogEX VERSION ${transmogex_core_version} LANGUAGES CXX)
if(PROJECT_VERSION_MAJOR GREATER 255 OR PROJECT_VERSION_MINOR GREATER 65535 OR
   PROJECT_VERSION_PATCH GREATER 4294967295 OR TRANSMOGEX_ALPHA_NUMBER GREATER 4294967295)
  message(FATAL_ERROR "VERSION exceeds RED4ext's version field limits.")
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

option(TRANSMOGEX_RELEASE_IPO "Enable interprocedural optimization for Release builds" ON)
if(TRANSMOGEX_RELEASE_IPO)
  include(CheckIPOSupported)
  check_ipo_supported(RESULT ipo_supported OUTPUT ipo_error LANGUAGES CXX)
  if(NOT ipo_supported)
    message(FATAL_ERROR "Release IPO is unavailable: ${ipo_error}")
  endif()
endif()
set(CMAKE_INTERPROCEDURAL_OPTIMIZATION_RELEASE ${TRANSMOGEX_RELEASE_IPO})

set(sdk_dir "${CMAKE_CURRENT_SOURCE_DIR}/vendor/RED4ext.SDK")
if(NOT EXISTS "${sdk_dir}/CMakeLists.txt")
  message(FATAL_ERROR "RED4ext.SDK is missing. Run git submodule update --init --recursive.")
endif()

set(RED4EXT_HEADER_ONLY OFF)
add_subdirectory("${sdk_dir}" EXCLUDE_FROM_ALL)

include(CTest)
add_subdirectory(native)

set(framework_mod "${CMAKE_CURRENT_SOURCE_DIR}/mod/TransmogEX")
set(washroom_mod "${CMAKE_CURRENT_SOURCE_DIR}/mod/ImmersiveWashroom")
install(DIRECTORY "${framework_mod}/bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/"
  DESTINATION bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX
  CONFIGURATIONS Release FILES_MATCHING PATTERN "*.lua" PATTERN "TransmogEX.json")
install(FILES "${framework_mod}/r6/input/TransmogEX.xml" "${washroom_mod}/r6/input/ImmersiveWashroom.xml"
  DESTINATION r6/input CONFIGURATIONS Release)
install(FILES "${framework_mod}/r6/tweaks/TransmogEX/TransmogEX.PromptV1.yaml"
  DESTINATION r6/tweaks/TransmogEX CONFIGURATIONS Release)
set(bathroom_project "${CMAKE_CURRENT_SOURCE_DIR}/assets/TransmogEX_Bathroom")
set(bathroom_archive "${CMAKE_CURRENT_BINARY_DIR}/bathroom/$<CONFIG>/TransmogEX_Bathroom.archive")
set(TRANSMOGEX_WOLVENKIT
  "${CMAKE_CURRENT_SOURCE_DIR}/tools/WolvenKit.Console-10.0.0-beta.1/WolvenKit.CLI.exe"
  CACHE FILEPATH "WolvenKit Console executable for rebuilding the bathroom archive")
set(TRANSMOGEX_ARCHIVE_PYTHON "${CMAKE_CURRENT_SOURCE_DIR}/tooling/.venv/Scripts/python.exe"
  CACHE FILEPATH "Python interpreter for the bathroom archive builder")
if(EXISTS "${TRANSMOGEX_WOLVENKIT}" AND EXISTS "${TRANSMOGEX_ARCHIVE_PYTHON}")
  file(GLOB_RECURSE bathroom_sources CONFIGURE_DEPENDS "${bathroom_project}/source/raw/transmogex/*.json")
  file(GLOB apartment_icon_sources CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/assets/icons/*.png")
  file(GENERATE OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/bathroom-sources.txt" CONTENT "${bathroom_sources};${apartment_icon_sources}\n")
  add_custom_command(OUTPUT "${bathroom_archive}"
    COMMAND "${TRANSMOGEX_ARCHIVE_PYTHON}" -m transmogex_tooling.cli assets
      --wolvenkit "${TRANSMOGEX_WOLVENKIT}" build --legacy
      --output "${CMAKE_CURRENT_BINARY_DIR}/bathroom/$<CONFIG>"
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/tooling/src/transmogex_tooling/archives.py"
      "${CMAKE_CURRENT_SOURCE_DIR}/tooling/src/transmogex_tooling/atlas.py"
      "${CMAKE_CURRENT_SOURCE_DIR}/tooling/uv.lock"
      "${CMAKE_CURRENT_BINARY_DIR}/bathroom-sources.txt" ${bathroom_sources} ${apartment_icon_sources}
    VERBATIM)
  add_custom_target(transmogex_bathroom_archive DEPENDS "${bathroom_archive}")
endif()
install(FILES "${bathroom_archive}" DESTINATION archive/pc/mod CONFIGURATIONS Release)
install(FILES
  "${framework_mod}/r6/scripts/EquipmentEx/EquipmentEx.reds"
  "${framework_mod}/r6/scripts/EquipmentEx/EquipmentEx.Global.reds"
  DESTINATION r6/scripts/EquipmentEx CONFIGURATIONS Release)

if(BUILD_TESTING)
  if(EXISTS "${TRANSMOGEX_ARCHIVE_PYTHON}")
    add_test(NAME transmogex.bathroom_assets
      COMMAND "${TRANSMOGEX_ARCHIVE_PYTHON}" "${CMAKE_CURRENT_SOURCE_DIR}/tooling/tests/verify_bathroom_assets.py")
    add_test(NAME transmogex.icon_atlas
      COMMAND "${TRANSMOGEX_ARCHIVE_PYTHON}" "${CMAKE_CURRENT_SOURCE_DIR}/tooling/tests/test_atlas.py")
  endif()
  find_program(TRANSMOGEX_LUA NAMES lua lua5.4 luajit)
  if(TRANSMOGEX_LUA)
    add_test(NAME transmogex.clothing
      COMMAND "${TRANSMOGEX_LUA}" "${CMAKE_CURRENT_SOURCE_DIR}/tests/cet/clothing.lua")
    add_test(NAME transmogex.presets
      COMMAND "${TRANSMOGEX_LUA}" "${CMAKE_CURRENT_SOURCE_DIR}/tests/cet/presets.lua")
    add_test(NAME transmogex.window
      COMMAND "${TRANSMOGEX_LUA}" "${CMAKE_CURRENT_SOURCE_DIR}/tests/cet/window.lua")
    add_test(NAME transmogex.calibration
      COMMAND "${TRANSMOGEX_LUA}" "${CMAKE_CURRENT_SOURCE_DIR}/tests/cet/calibration.lua")
    add_test(NAME transmogex.bathroom_camera
      COMMAND "${TRANSMOGEX_LUA}" "${CMAKE_CURRENT_SOURCE_DIR}/tests/cet/bathroom_camera.lua")
    set_tests_properties(transmogex.clothing transmogex.presets transmogex.window transmogex.calibration transmogex.bathroom_camera
      PROPERTIES WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")
  endif()
endif()
