cmake_minimum_required(VERSION 4.2)

file(READ "${NATIVE_SCRIPT}" native_script)
if(DEFINED ADDITIONAL_NATIVE_SCRIPT)
  file(READ "${ADDITIONAL_NATIVE_SCRIPT}" additional_native_script)
  string(APPEND native_script "\n${additional_native_script}")
endif()
string(REGEX MATCHALL "public native func TXEX_[A-Za-z0-9_]+" native_declarations "${native_script}")
if(NOT native_declarations)
  message(FATAL_ERROR "No preset native declarations found in ${NATIVE_SCRIPT}")
endif()
file(STRINGS "${PLUGIN}" native_names REGEX "^TXEX_[A-Za-z0-9_]+$")
foreach(declaration IN LISTS native_declarations)
  string(REGEX MATCH "TXEX_[A-Za-z0-9_]+" native_name "${declaration}")
  if(NOT native_name IN_LIST native_names)
    message(FATAL_ERROR "Missing preset native binding name ${native_name}: ${PLUGIN}")
  endif()
endforeach()

execute_process(
  COMMAND "${DUMPBIN}" /nologo /headers /exports /dependents "${PLUGIN}"
  OUTPUT_VARIABLE inspection
  COMMAND_ERROR_IS_FATAL ANY
)
string(REPLACE "\r\n" "\n" inspection "${inspection}")

if(NOT inspection MATCHES "[\n]File Type: DLL[\n]" OR NOT inspection MATCHES "8664 machine \\(x64\\)")
  message(FATAL_ERROR "Expected an x64 DLL: ${PLUGIN}")
endif()

if(RELEASE_PDB AND (NOT EXISTS "${RELEASE_PDB}" OR NOT inspection MATCHES "RSDS,[^\n]*, TransmogEX\\.pdb"))
  message(FATAL_ERROR "Release DLL must reference its separate TransmogEX.pdb by filename.")
endif()

foreach(entry IN ITEMS Main Query Supports)
  # With symbols loaded, DUMPBIN appends the name at the RVA after the export.
  # It can be a Debug thunk or another symbol folded into the same Release RVA.
  set(export_row "[\n][ \t]+[0-9]+[ \t]+[0-9A-Fa-f]+[ \t]+[0-9A-Fa-f]+[ \t]+${entry}([ \t]+=[ \t]+[^\n]+)?[ \t]*[\n]")
  if(NOT inspection MATCHES "${export_row}")
    message(FATAL_ERROR "Missing RED4ext export ${entry}: ${PLUGIN}")
  endif()
endforeach()

string(TOLOWER "${inspection}" inspection)
string(REGEX MATCHALL "[\n][ \t]+[a-z0-9_.-]+\\.dll[ \t]*" imported_dlls "${inspection}")
if(NOT imported_dlls)
  message(FATAL_ERROR "DUMPBIN did not list any imported DLLs: ${PLUGIN}")
endif()

# The SDK uses MessageBoxW.
foreach(import IN LISTS imported_dlls)
  string(STRIP "${import}" import)
  if(import STREQUAL "user32.dll")
    execute_process(
      COMMAND "${DUMPBIN}" /nologo /imports:USER32.dll "${PLUGIN}"
      OUTPUT_VARIABLE user32_inspection
      COMMAND_ERROR_IS_FATAL ANY
    )
    string(REPLACE "\r\n" "\n" user32_inspection "${user32_inspection}")
    string(REPLACE "\n" ";" user32_imports "${user32_inspection}")
    list(FILTER user32_imports INCLUDE REGEX "^[ \t]+[0-9A-Fa-f]+[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*$")
    foreach(symbol IN LISTS user32_imports)
      if(NOT symbol MATCHES "^[ \t]+[0-9A-Fa-f]+[ \t]+MessageBoxW[ \t]*$")
        message(FATAL_ERROR "Unexpected USER32 import ${symbol}: ${PLUGIN}")
      endif()
    endforeach()
  elseif(NOT import MATCHES "^(kernel32|bcrypt|shell32|ole32)\\.dll$")
    message(FATAL_ERROR "Unexpected DLL import ${import}: ${PLUGIN}")
  endif()
endforeach()
