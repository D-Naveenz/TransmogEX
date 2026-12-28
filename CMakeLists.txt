cmake_minimum_required(VERSION 4.2)
project(TransmogEXChecks LANGUAGES NONE)

enable_testing()
find_program(UV_EXECUTABLE uv REQUIRED)
add_test(NAME transmogex.workspace
  COMMAND "${UV_EXECUTABLE}" run --project tools --locked python -m transmogex_tooling.cli check)
set_tests_properties(transmogex.workspace PROPERTIES WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")
