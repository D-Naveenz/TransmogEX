module TransmogEX.Diagnostics

private native func WriteNativeLog(message: String) -> Void

public func Info(source: String, message: String) -> Void {
  WriteNativeLog("[" + source + "] " + message);
}

public func Trace(source: String, message: String) -> Void {
  let stack = GetStackTrace(12, false);
  let index = 0;
  while index < ArraySize(stack) {
    message += "\n  " + NameToString(stack[index].class) + "." + NameToString(stack[index].function);
    index += 1;
  };
  Info(source, message);
}
