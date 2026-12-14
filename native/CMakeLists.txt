add_library(TransmogEX SHARED Plugin.cpp ScriptCompatibility.cpp ScriptDiagnostics.cpp)
set_target_properties(TransmogEX PROPERTIES CXX_SCAN_FOR_MODULES OFF)
target_link_libraries(TransmogEX PRIVATE RED4ext::SDK)
target_compile_definitions(TransmogEX PRIVATE
  TRANSMOGEX_VERSION_MAJOR=${PROJECT_VERSION_MAJOR}
  TRANSMOGEX_VERSION_MINOR=${PROJECT_VERSION_MINOR}
  TRANSMOGEX_VERSION_PATCH=${PROJECT_VERSION_PATCH}
)

set(plugin_dir red4ext/plugins/TransmogEX)
install(TARGETS TransmogEX RUNTIME DESTINATION "${plugin_dir}" CONFIGURATIONS Release)
install(FILES "${PROJECT_SOURCE_DIR}/LICENSE.txt"
  DESTINATION "${plugin_dir}/licenses" CONFIGURATIONS Release)
install(FILES "${sdk_dir}/LICENSE.md"
  DESTINATION "${plugin_dir}/licenses" RENAME RED4ext.SDK-LICENSE.md CONFIGURATIONS Release)
install(FILES "${sdk_dir}/THIRD_PARTY_LICENSES.md"
  DESTINATION "${plugin_dir}/licenses" RENAME RED4ext.SDK-THIRD_PARTY_LICENSES.md CONFIGURATIONS Release)

if(BUILD_TESTING)
  get_filename_component(msvc_bin_dir "${CMAKE_CXX_COMPILER}" DIRECTORY)
  find_program(TRANSMOGEX_DUMPBIN NAMES dumpbin HINTS "${msvc_bin_dir}" REQUIRED)
  add_test(NAME transmogex.plugin_binary
    COMMAND "${CMAKE_COMMAND}"
      "-DDUMPBIN=${TRANSMOGEX_DUMPBIN}"
      "-DPLUGIN=$<TARGET_FILE:TransmogEX>"
      -P "${PROJECT_SOURCE_DIR}/cmake/VerifyPlugin.cmake"
  )
endif()
