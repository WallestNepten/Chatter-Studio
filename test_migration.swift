import Foundation
@main struct Test {
 static func main() throws {
  let fm = FileManager.default
  let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? fm.removeItem(at: base) }
  let old = base.appendingPathComponent("old"), new = base.appendingPathComponent("new")
  try fm.createDirectory(at: old.appendingPathComponent("voices"), withIntermediateDirectories: true)
  try fm.createDirectory(at: new.appendingPathComponent("voices"), withIntermediateDirectories: true)
  try Data("old".utf8).write(to: old.appendingPathComponent("voices/a.wav"))
  try Data("new".utf8).write(to: new.appendingPathComponent("voices/a.wav"))
  try Data("saved".utf8).write(to: old.appendingPathComponent("presets.json"))
  try Data("ignore".utf8).write(to: old.appendingPathComponent("app.py"))
  let legacy = UserDefaults(suiteName: UUID().uuidString)!, final = UserDefaults(suiteName: UUID().uuidString)!
  legacy.set("original text", forKey: "manuscript")
  legacy.set(["old": "Friendly name"], forKey: "voiceLabels")
  legacy.set(Data("cast".utf8), forKey: "cast.example")
  legacy.set(Data("quality".utf8), forKey: "qualityV1")
  legacy.set("secret", forKey: "unrelated")
  final.set("current voice", forKey: "narrator")
  let first = try DataMigration.run(source: old, destination: new, sourcePreferences: legacy, destinationPreferences: final)
  assert(first.files == 1 && first.conflicts == 1 && first.preferences == 4)
  assert(final.string(forKey: "manuscript") == "original text")
  assert(final.string(forKey: "narrator") == "current voice")
  assert(final.dictionary(forKey: "voiceLabels")?["old"] as? String == "Friendly name")
  assert(final.data(forKey: "cast.example") == Data("cast".utf8))
  assert(final.data(forKey: "qualityV1") == Data("quality".utf8))
  assert(final.object(forKey: "unrelated") == nil)
  assert(!fm.fileExists(atPath: new.appendingPathComponent("app.py").path))
  let again = try DataMigration.run(source: old, destination: new, sourcePreferences: legacy, destinationPreferences: final)
  assert(again.files == 0 && again.preferences == 0)
  let kept = try Data(contentsOf: new.appendingPathComponent("voices/a.wav"))
  assert(kept == Data("new".utf8))
  print("PASS file and preference migration, conflicts, exclusions, repeat run")
 }
}
