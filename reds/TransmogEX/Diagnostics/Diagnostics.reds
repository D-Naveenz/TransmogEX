module TransmogEX.Diagnostics

/// Write an informational entry to the TransmogEX Codeware mod log.
/// Use a stable source label to identify the calling mod or feature.
public func Info(source: String, message: String) -> Void {
  ModLog(n"TransmogEX", "[" + source + "] " + message);
}

/// Write an informational entry with up to 12 frames from the current REDscript call stack.
/// With no frames available, the log still receives the source and message.
public func Trace(source: String, message: String) -> Void {
  let stack = GetStackTrace(12, false);
  let index = 0;
  while index < ArraySize(stack) {
    message
      += "\n  "
        + NameToString(stack[index].class)
        + "."
        + NameToString(stack[index].function);
    index += 1;
  }
  Info(source, message);
}

