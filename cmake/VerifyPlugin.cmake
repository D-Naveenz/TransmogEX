cmake_minimum_required(VERSION 4.2)

execute_process(
  COMMAND "${DUMPBIN}" /nologo /headers /exports /dependents "${PLUGIN}"
  OUTPUT_VARIABLE inspection
  COMMAND_ERROR_IS_FATAL ANY
)
string(REPLACE "\r\n" "\n" inspection "${inspection}")

if(NOT inspection MATCHES "[\n]File Type: DLL[\n]" OR NOT inspection MATCHES "8664 machine \\(x64\\)")
  message(FATAL_ERROR "Expected an x64 DLL: ${PLUGIN}")
endif()

foreach(entry IN ITEMS Main Query Supports)
  # Debug exports can include DUMPBIN's annotation for an incremental-link thunk.
  set(export_name "${entry}([ \t]+=[ \t]+@ILT\\+[0-9]+\\(${entry}\\))?")
  set(export_row "[\n][ \t]+[0-9]+[ \t]+[0-9A-Fa-f]+[ \t]+[0-9A-Fa-f]+[ \t]+${export_name}[ \t]*[\n]")
  if(NOT inspection MATCHES "${export_row}")
    message(FATAL_ERROR "Missing RED4ext export ${entry}: ${PLUGIN}")
  endif()
endforeach()

string(TOLOWER "${inspection}" inspection)
string(REGEX MATCHALL "[\n][ \t]+[a-z0-9_.-]+\\.dll[ \t]*" imported_dlls "${inspection}")
if(NOT imported_dlls)
  message(FATAL_ERROR "DUMPBIN did not list any imported DLLs: ${PLUGIN}")
endif()

# The bootstrap only needs Windows Kernel32. Review new system imports before allowing them.
foreach(import IN LISTS imported_dlls)
  string(STRIP "${import}" import)
  if(NOT import STREQUAL "kernel32.dll")
    message(FATAL_ERROR "Unexpected DLL import ${import}: ${PLUGIN}")
  endif()
endforeach()
