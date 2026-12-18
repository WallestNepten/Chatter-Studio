import Foundation

// Copy only user content. Existing destination files always win; sources are never changed.
enum DataMigration {
 static let files = ["presets.json", "voice-metadata.json", "current-import.json", "pronunciation.json"]
 static let directories = ["voices", "Audio/Saved", "Project"]
 static let preferenceKeys: Set<String> = ["manuscript", "narrator", "lastControls", "advancedValues", "pauseExtra", "advancedExpanded", "voiceLabels", "qualityV1"]
 static func isUserPreference(_ key: String) -> Bool {
  preferenceKeys.contains(key) || key.hasPrefix("cast.") || key.hasPrefix("advancedPreset.") || key.hasPrefix("pauseExtraPreset.")
 }
 static func isLink(_ url: URL) -> Bool {
  (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? true
 }
 static func copyMissing(_ source: URL, _ target: URL, _ fm: FileManager) throws -> (Int, Int) {
  guard fm.fileExists(atPath: source.path), !isLink(source) else { return (0, 0) }
  var count = 0, conflicts = 0
  if (try source.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
   try fm.createDirectory(at: target, withIntermediateDirectories: true)
   for child in try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: [.isSymbolicLinkKey], options: [.skipsHiddenFiles]) {
    let result = try copyMissing(child, target.appendingPathComponent(child.lastPathComponent), fm)
    count += result.0; conflicts += result.1
   }
  } else if fm.fileExists(atPath: target.path) {
   conflicts += 1
  } else {
   try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
   let staged = target.deletingLastPathComponent().appendingPathComponent(".migration-" + UUID().uuidString)
   do {
    try fm.copyItem(at: source, to: staged)
    try fm.moveItem(at: staged, to: target)
   } catch {
    try? fm.removeItem(at: staged)
    throw error
   }
   count += 1
  }
  return (count, conflicts)
 }
 static func run(source: URL, destination: URL, sourcePreferences: UserDefaults, destinationPreferences: UserDefaults, fm: FileManager = .default) throws -> (files: Int, conflicts: Int, preferences: Int) {
  guard source.standardizedFileURL != destination.standardizedFileURL,
        !destination.standardizedFileURL.path.hasPrefix(source.standardizedFileURL.path + "/"),
        !source.standardizedFileURL.path.hasPrefix(destination.standardizedFileURL.path + "/") else {
   throw CocoaError(.fileReadInvalidFileName)
  }
  var filesCopied = 0, conflicts = 0, prefsCopied = 0
  for name in files + directories {
   let result = try copyMissing(source.appendingPathComponent(name), destination.appendingPathComponent(name), fm)
   filesCopied += result.0; conflicts += result.1
  }
  for (key, value) in sourcePreferences.dictionaryRepresentation() where isUserPreference(key) {
   if destinationPreferences.object(forKey: key) == nil {
    destinationPreferences.set(value, forKey: key); prefsCopied += 1
   }
  }
  return (filesCopied, conflicts, prefsCopied)
 }
 static func upgradeInstalledApp() {
  let home = FileManager.default.homeDirectoryForCurrentUser
  let old = home.appendingPathComponent("ChatterStudio")
  let new = home.appendingPathComponent("Library/Application Support/ChatterStudio")
  guard let oldPrefs = UserDefaults(suiteName: "local.patternsix.ChatterStudio") else { return }
  do {
   let result = try run(source: old, destination: new, sourcePreferences: oldPrefs, destinationPreferences: .standard)
   if result.files > 0 || result.conflicts > 0 || result.preferences > 0 {
    NSLog("Chatter Studio upgrade: copied %d files, preserved %d destination conflicts, imported %d preferences", result.files, result.conflicts, result.preferences)
   }
  } catch {
   NSLog("Chatter Studio upgrade could not complete: %@", error.localizedDescription)
  }
 }
}
