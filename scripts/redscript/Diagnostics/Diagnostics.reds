module TransmogEX.Diagnostics

private native func WriteNativeLog(message: String) -> Void

/// Write an informational entry to the TransmogEX RED4ext log after the plugin and scripts are loaded.
/// Use a stable source label to identify the calling mod or feature. The bridge consumes the text during the call.
public func Info(source: String, message: String) -> Void {
  WriteNativeLog("[" + source + "] " + message);
}

/// Write an informational entry with up to 12 frames from the current REDscript call stack.
/// With no frames available, the log still receives the source and message.
public func Trace(source: String, message: String) -> Void {
  let stack = GetStackTrace(12, false);
  let index = 0;
  while index < ArraySize(stack) {
    message += "\n  " + NameToString(stack[index].class) + "." + NameToString(stack[index].function);
    index += 1;
  };
  Info(source, message);
}
