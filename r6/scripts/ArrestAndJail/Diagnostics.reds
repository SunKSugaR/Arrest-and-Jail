@if(ModuleExists("RedFileSystem"))
import RedFileSystem.*

@if(ModuleExists("RedFileSystem"))
public class AAJDiagnosticStorage extends ScriptableService {
  private let storage: ref<FileSystemStorage>;

  private cb func OnLoad() {
    this.storage = FileSystem.GetStorage("ArrestAndJail");
  }

  public func Write(lines: array<String>) -> Bool {
    if !IsDefined(this.storage) { return false; }
    let file = this.storage.GetFile("diagnostics.txt");
    return IsDefined(file) && file.WriteLines(lines);
  }
}

@if(ModuleExists("RedFileSystem"))
public func AAJWriteDiagnostics(lines: array<String>) -> CName {
  let writer = GameInstance.GetScriptableServiceContainer().GetService(n"AAJDiagnosticStorage") as AAJDiagnosticStorage;
  return IsDefined(writer) && writer.Write(lines) ? n"AAJ-UI-309" : n"AAJ-UI-310";
}

@if(!ModuleExists("RedFileSystem"))
public func AAJWriteDiagnostics(lines: array<String>) -> CName { return n"AAJ-UI-308"; }
