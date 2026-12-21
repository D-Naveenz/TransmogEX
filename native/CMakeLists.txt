add_library(transmogex_presets STATIC Wardrobe/PresetCatalog.cpp Wardrobe/PresetBackup.cpp)
set_target_properties(transmogex_presets PROPERTIES CXX_SCAN_FOR_MODULES OFF)
target_include_directories(transmogex_presets PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}")

add_library(transmogex_locations STATIC Locations/LocationRegistry.cpp)
set_target_properties(transmogex_locations PROPERTIES CXX_SCAN_FOR_MODULES OFF)
target_include_directories(transmogex_locations PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}")

add_library(TransmogEX SHARED Plugin.cpp Wardrobe/PresetNative.cpp Locations/LocationNative.cpp)
set_target_properties(TransmogEX PROPERTIES CXX_SCAN_FOR_MODULES OFF)
target_link_libraries(TransmogEX PRIVATE RED4ext::SDK transmogex_presets transmogex_locations)
target_link_options(TransmogEX PRIVATE
  "$<$<CONFIG:Release>:/DEBUG:FULL;/OPT:REF;/OPT:ICF;/INCREMENTAL:NO;/PDBALTPATH:TransmogEX.pdb>"
)
target_compile_definitions(TransmogEX PRIVATE
  TRANSMOGEX_VERSION_MAJOR=${PROJECT_VERSION_MAJOR}
  TRANSMOGEX_VERSION_MINOR=${PROJECT_VERSION_MINOR}
  TRANSMOGEX_VERSION_PATCH=${PROJECT_VERSION_PATCH}
  TRANSMOGEX_ALPHA_NUMBER=${TRANSMOGEX_ALPHA_NUMBER}
)

set(plugin_dir red4ext/plugins/TransmogEX)
install(TARGETS TransmogEX RUNTIME DESTINATION "${plugin_dir}" CONFIGURATIONS Release)
install(DIRECTORY "${PROJECT_SOURCE_DIR}/scripts/redscript/"
  DESTINATION "${plugin_dir}/Scripts" CONFIGURATIONS Release FILES_MATCHING PATTERN "*.reds")
install(FILES "${PROJECT_SOURCE_DIR}/compatibility/EquipmentEx/PresetMigration.reds"
  DESTINATION "${plugin_dir}/Scripts/PresetMigration" CONFIGURATIONS Release)
install(FILES "${PROJECT_SOURCE_DIR}/compatibility/EquipmentEx/LICENSE"
  DESTINATION "${plugin_dir}/licenses" RENAME EquipmentEx-LICENSE.txt CONFIGURATIONS Release)
install(FILES "${PROJECT_SOURCE_DIR}/LICENSE.txt"
  DESTINATION "${plugin_dir}/licenses" CONFIGURATIONS Release)
install(FILES "${sdk_dir}/LICENSE.md"
  DESTINATION "${plugin_dir}/licenses" RENAME RED4ext.SDK-LICENSE.md CONFIGURATIONS Release)
install(FILES "${sdk_dir}/THIRD_PARTY_LICENSES.md"
  DESTINATION "${plugin_dir}/licenses" RENAME RED4ext.SDK-THIRD_PARTY_LICENSES.md CONFIGURATIONS Release)

if(BUILD_TESTING)
  add_executable(transmogex_location_tests "${PROJECT_SOURCE_DIR}/tests/native/LocationRegistry.cpp")
  set_target_properties(transmogex_location_tests PROPERTIES CXX_SCAN_FOR_MODULES OFF)
  target_link_libraries(transmogex_location_tests PRIVATE transmogex_locations)
  add_test(NAME transmogex.locations COMMAND transmogex_location_tests)

  add_executable(transmogex_preset_catalog_tests "${PROJECT_SOURCE_DIR}/tests/native/PresetCatalog.cpp")
  set_target_properties(transmogex_preset_catalog_tests PROPERTIES CXX_SCAN_FOR_MODULES OFF)
  target_link_libraries(transmogex_preset_catalog_tests PRIVATE transmogex_presets)
  add_test(NAME transmogex.preset_catalog COMMAND transmogex_preset_catalog_tests
    "${CMAKE_CURRENT_BINARY_DIR}/preset-test-$<CONFIG>")

  get_filename_component(msvc_bin_dir "${CMAKE_CXX_COMPILER}" DIRECTORY)
  find_program(TRANSMOGEX_DUMPBIN NAMES dumpbin HINTS "${msvc_bin_dir}" REQUIRED)
  add_test(NAME transmogex.plugin_binary
    COMMAND "${CMAKE_COMMAND}"
      "-DDUMPBIN=${TRANSMOGEX_DUMPBIN}"
      "-DPLUGIN=$<TARGET_FILE:TransmogEX>"
      "-DRELEASE_PDB=$<$<CONFIG:Release>:$<TARGET_PDB_FILE:TransmogEX>>"
      "-DNATIVE_SCRIPT=${PROJECT_SOURCE_DIR}/scripts/redscript/NativePresetService.reds"
      -P "${PROJECT_SOURCE_DIR}/cmake/VerifyPlugin.cmake"
  )
endif()
