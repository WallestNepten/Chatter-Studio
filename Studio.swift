import Foundation
import CryptoKit
struct Speech:Identifiable {
 let id:Int
 let before:String
 let quote:String
 let after:String
 let tagged:String
 let guess:String
 var reason:String=""
 var span=NSRange(location:0,length:0)
}
struct Casting:Codable,Equatable {
 var voices:[String:String]=[:]
 var overrides:[Int:String]=[:]
 var aliases:[String:String]=[:]
 var extra:[String]=[]
 var lineVoices:[Int:String]?=nil
 func canonical(_ name:String)->String {
  var n=name
  for _ in 0..<aliases.count {guard let a=aliases[n] else {break};n=a}
  return n
 }
 func role(_ line:Speech)->String {canonical(overrides[line.id] ?? line.tagged)}
 func speakers(_ lines:[Speech])->[String]{
  var all=Set((extra+Array(voices.keys)).map(canonical))
  for l in lines {all.insert(role(l));all.insert(canonical(l.tagged))}
  return all.subtracting(["","Narrator"]).sorted()
 }
 func plan(_ lines:[Speech],_ range:Range<Int>,_ narrator:String,_ available:[String],_ breaks:[PauseBreak]=[])->[[String:String]]{
  var spans=[[String:String]]()
  // Narration text that starts at `start` in the manuscript. Breaks inside it become pause markers between spans.
  func hasBreak(_ s:String,_ start:Int)->Bool{
   let n=(s as NSString).length
   return breaks.contains{$0.offset>=start && $0.offset<=start+n}
  }
  func addBroken(_ s:String,_ start:Int){
   let n=(s as NSString).length
   let inside=breaks.filter{$0.offset>=start && $0.offset<=start+n}.map{PauseBreak(offset:$0.offset-start,skip:$0.skip,kind:$0.kind,ms:$0.ms)}
   for p in splitAtBreaks(s,inside,in:NSRange(location:0,length:n),trimEdges:false){
    switch p{
    case .text(let t):spans.append(["voice":narrator,"text":t])
    case .gap(let kind,let ms):spans.append(["break":kind,"ms":String(ms)])
    }
   }
  }
  for i in range {
   let l=lines[i]
   let beforeStart = i==0 ? 0:NSMaxRange(lines[i-1].span)
   if i>0 && i==range.lowerBound {}
   else if hasBreak(l.before,beforeStart) {addBroken(l.before,beforeStart)}
   else if !l.before.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {spans.append(["voice":narrator,"text":l.before])}
   else if !l.before.isEmpty && !spans.isEmpty && spans[spans.count-1]["text"] != nil {spans[spans.count-1]["text"]! += l.before}
   let v=lineVoices?[l.id] ?? voices[role(l)] ?? narrator
   spans.append(["voice":available.contains(v) ? v:narrator,"text":l.quote])
   if i==lines.count-1 && !l.after.isEmpty {
    let afterStart=NSMaxRange(l.span)
    if hasBreak(l.after,afterStart) {addBroken(l.after,afterStart)} else {spans.append(["voice":narrator,"text":l.after])}
   }
  }
  return spans
 }
}
func castKey(_ text:String)->String {
 "cast."+SHA256.hash(data:Data(text.utf8)).map{String(format:"%02x",$0)}.joined()
}
func scanDialogue(_ text:String,_ saved:Casting=Casting())->[Speech] {
 let src=text as NSString
 let regex=try! NSRegularExpression(pattern:#"“[^“”\n]+”|"[^"\n]+"|(?<![\p{L}])‘[^‘\n]+?’(?![\p{L}])|(?<![\p{L}])'[^'\n]+?'(?![\p{L}])"#)
 let matches=regex.matches(in:text,range:NSRange(location:0,length:src.length))
 let name=#"((?:(?:Mr|Mrs|Ms|Dr|Prof)\.? |Miss |Captain |Officer )?\p{Lu}[\p{L}’'\-]+(?: \p{Lu}[\p{L}’'\-]+)?)"#
 let verb=#"(?i:said|says|asked|asks|whispered|whispers|replied|replies|answered|answers|shouted|yelled|called|muttered|murmured|cried|exclaimed|added|continued|insisted|explained|warned|laughed|snapped|sighed|remarked|screamed|demanded|suggested|wondered|began|interrupted|responded|agreed|announced|admitted|protested|repeated|offered|mumbled|pleaded|declared|countered|objected|observed|called out|chimed in|went on|broke in|cut in|shot back|told (?:him|her|them|me|us))"#
 let tag="(?:"+name+" +(?:[a-z]+ly +)?"+verb+"|"+verb+" +"+name+")"
 func rx(_ p:String)->NSRegularExpression {try! NSRegularExpression(pattern:p)}
 let prefix=rx(#"(?:^|[.!?;:]\s*|,\s+(?:and |but )?|\b(?:and|then) +)"# + tag + #"\b[^.!?;\n]{0,85}[,.:!?—-]\s*$"#)
 let suffix=rx(#"^[ \t]*[,—-]?[ \t]*"# + tag + #"\b"#)
 let pronoun=rx(#"(?i)^\s*[,—-]?\s*(?:he|she|they|i)\s+(?:[a-z]+ly\s+)?"#+verb+#"\b"#)
 let action=rx(#"(?:^|[.!?;]\s+|, (?:and |but )?|\b[Tt]hen )"#+name+#"(?:[’']s (?:hand|voice|mouth|eyes|face|head)\b|(?:, who [^,]{1,90},)? (?:had |was |is |has |already |finally |just |slowly |quietly |suddenly |quickly |still |also |now )*(?:shrugged|nodded|smiled|grinned|frowned|leaned|stepped|spoke|turned|looked|stared|shook|lifted|lowered|raised|set|put|pressed|held|pointed|took|glanced|sat|stood|rolled|waved|blinked|paused|opened|closed|read|reached|drew|breathed|pushed|pulled|pulling|typing|on (?:his|her|their) feet|mid-rant|the first to say|pinched|cleared|tilted|folded|walked|stopped|laughed|sounded|smirked|straightened|tapped|squeezed|stiffened|hesitated|flinched|watched|peered|stretched|bent|broke|spun|jumped|crossed|grabbed|leaning|sitting|standing)\b)"#)
 let reject:Set<String>=["I","It","He","She","They","We","You","The","Someone","Somebody","Nobody","Everybody","Everyone","Then","That","This","Who","What","No","Yes","A","An","His","Her","Their","Another","One","But","And","Nothing","Something","There","Now","Finally","At","As","When","After","Before","Still","All","For","In","On","None","Both","My","Our"]
 func find(_ re:NSRegularExpression,_ str:String)->String{
  let n=str as NSString
  for m in re.matches(in:str,range:NSRange(location:0,length:n.length)).reversed() {
   let value=n.substring(with:m.range(at:m.range(at:1).location==NSNotFound ? 2:1))
   if !reject.contains(String(value.split(separator:" ").first ?? "")){return value}
  }
  return ""
 }
 func test(_ re:NSRegularExpression,_ str:String)->Bool {re.firstMatch(in:str,range:NSRange(location:0,length:(str as NSString).length)) != nil}
 let breaks=CharacterSet.newlines
 var lines=[Speech](),speaker=[String](),why=[String](),prior=[String](),following=[String]()
 for (i,m) in matches.enumerated(){
  let start=i==0 ? 0:NSMaxRange(matches[i-1].range)
  let end=i+1==matches.count ? src.length:matches[i+1].range.location
  let before=src.substring(with:NSRange(location:start,length:m.range.location-start))
  let after=src.substring(with:NSRange(location:NSMaxRange(m.range),length:end-NSMaxRange(m.range)))
  let a=String((before.components(separatedBy:breaks).last ?? "").suffix(400)).trimmingCharacters(in:.whitespaces)
  let b=String((after.components(separatedBy:breaks).first ?? "").prefix(200)).trimmingCharacters(in:.whitespaces)
  let pre=find(prefix,a),post=find(suffix,b)
  let direct=post.isEmpty ? pre:post
  lines.append(Speech(id:i,before:before,quote:src.substring(with:m.range),after:after,tagged:direct,guess:""))
  speaker.append(direct);why.append(direct.isEmpty ? "":"Speech tag")
  prior.append(a);following.append(b)
 }
 let known=Set(speaker+Array(saved.overrides.values)+Array(saved.voices.keys)+saved.extra).subtracting(["","Narrator"])
 let embedded=rx(#"(?i)(?:\b(?:like|song|called|named|word|phrase|term|notes of|labelled|labeled|read as|means|titled|spelled|pronounced)|\b(?:this|that))$"#)
 let cut=rx(#"^\p{Lu}[\p{L}’'-]+ cut (\p{Lu}[\p{L}’'-]+) off\b"#)
 let namedVoice=rx(#"\b(\p{Lu}[\p{L}'’\-]+)['’]s voice\b"#)
 let enumerateLines=rx(#"(?i)^(another|then|next|someone else|a different voice)[,.: ]*$"#)
 let newTurn=rx(#"(?i)^(?:he|she|they) (?:said|asked|yelled|shouted|whispered|replied|answered|added|continued)\b"#)
 let trailing=rx(#"^[a-z]"#)
 let firstPerson=rx(#"^(?:I|We)\b"#)
 var groups=[[Int]]()
 for i in lines.indices {
  let l=lines[i], a=prior[i], b=following[i]
  if i==0 || l.before.rangeOfCharacter(from:breaks) != nil {groups.append([])}
  groups[groups.count-1].append(i)
  if let choice=saved.overrides[i] {speaker[i]=choice;why[i]="Manual";continue}
  if !speaker[i].isEmpty {continue}
  if !a.isEmpty && test(embedded,a) && !test(pronoun,b) && l.quote.count<65 {
   speaker[i]="Narrator";why[i]="Quoted phrase";continue
  }
  let subject=find(action,a),afterAction=find(action,b),interrupted=find(cut,b)
  let named=find(namedVoice,a)
  if known.contains(named) {speaker[i]=named;why[i]="Named voice";continue}
  if known.contains(interrupted) {speaker[i]=interrupted;why[i]="Interrupted speaker";continue}
  if (known.contains(subject) || (!subject.isEmpty && test(pronoun,b))) && !test(firstPerson,a) {
   speaker[i]=subject;why[i]=test(pronoun,b) ? "Pronoun + action":"Action before quote"
  }else if a.isEmpty && known.contains(afterAction) && !test(trailing,b) && !b.contains(" said,") {
   speaker[i]=afterAction;why[i]="Action after quote"
  }
 }
 // Only carry a single unambiguous speaker within the same paragraph.
 func groupName(_ g:[Int])->String {
  let set=Set(g.map{speaker[$0]}).subtracting(["","Narrator"])
  return set.count==1 ? set.first!:""
 }
 func assign(_ g:[Int],_ who:String,_ reason:String){
  guard !who.isEmpty else{return}
  for i in g where speaker[i].isEmpty && saved.overrides[i]==nil {speaker[i]=who;why[i]=reason}
 }
 for g in groups {
  let unique=groupName(g)
  var last="",sequence=false
  for i in g {
   if test(enumerateLines,prior[i]) {sequence=true}
   if !speaker[i].isEmpty {
    if speaker[i] != "Narrator" {last=speaker[i];sequence=false}
    continue
   }
   if sequence || saved.overrides[i] != nil {continue}
   if !last.isEmpty && test(newTurn,prior[i]) {assign([i],last,"Continuing speech")}
   else if !unique.isEmpty {assign([i],unique,"Same paragraph")}
  }
 }
 // Interpolate only when named turns on both sides support the same two-person exchange.
 func joined(_ k:Int)->Bool{
  let gap=lines[groups[k][0]].before
  return gap.count<=165 && gap.components(separatedBy:"\n").count<=2 && !gap.contains("***") && !gap.contains("⁂")
 }
 var guesses=[String](repeating:"",count:lines.count)
 for k in groups.indices where groupName(groups[k]).isEmpty {
  let g=groups[k]
  guard g.allSatisfy({speaker[$0].isEmpty}) else{continue}
  var left=[(Int,String)](),right=[(Int,String)]()
  var j=k
  while j>0 && k-j<6 && joined(j){
   j-=1
   let who=groupName(groups[j])
   if !who.isEmpty {left.append((j,who))}
   if left.count==2 {break}
  }
  j=k
  while j+1<groups.count && j-k<6 && joined(j+1){
   j+=1
   let who=groupName(groups[j])
   if !who.isEmpty {right.append((j,who))}
   if right.count==2 {break}
  }
  let anchors=left+right
  let pair=Set(anchors.map{$0.1})
  guard pair.count==2,let anchor=left.first else{continue}
  let other=pair.first{$0 != anchor.1}!
  func expected(_ pos:Int)->String {abs(pos-anchor.0)%2==0 ? anchor.1:other}
  let candidate=expected(k)
  let quote=lines[g[0]].quote.dropFirst().trimmingCharacters(in:.whitespaces)
  guard !quote.hasPrefix(candidate+",") && !quote.hasPrefix(candidate+"!") else{continue}
  let consistent=anchors.allSatisfy{expected($0.0)==$0.1}
  if consistent && !right.isEmpty && anchors.count>=3 && prior[g[0]].isEmpty {
   assign(g,candidate,"Dialogue turns")
  } else if consistent || (left.count==2 && left[1].1 != anchor.1) {
   for i in g {guesses[i]=candidate}
  }
 }
 return lines.map{l in Speech(id:l.id,before:l.before,quote:l.quote,after:l.after,tagged:why[l.id]=="Manual" ? l.tagged:speaker[l.id],guess:guesses[l.id],reason:why[l.id],span:matches[l.id].range)}
}
import Combine
import SwiftUI
typealias LocalState<T> = SwiftUI.State<T>
import AVFoundation
import UniformTypeIdentifiers

struct PerformanceSnapshot:Codable {
 var stage="Not running"
 var backend="—"
 var device="—"
 var model="—"
 var segment=0
 var totalSegments=0
 var elapsed=0.0
 var segmentElapsed=0.0
 var audioDuration=0.0
 var speed=0.0
 var rssBytes=0
}

func shellMetric(_ arguments:[String])->String {
 let p=Process(),out=Pipe();p.executableURL=URL(fileURLWithPath:"/bin/ps");p.arguments=arguments;p.standardOutput=out
 do {try p.run();p.waitUntilExit();return String(decoding:out.fileHandleForReading.readDataToEndOfFile(),as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)} catch {return ""}
}
func memoryPressureMetric()->String {
 let p=Process(),out=Pipe();p.executableURL=URL(fileURLWithPath:"/usr/bin/memory_pressure");p.arguments=["-Q"];p.standardOutput=out;p.standardError=out
 do {try p.run();p.waitUntilExit();return String(decoding:out.fileHandleForReading.readDataToEndOfFile(),as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)} catch {return "Unavailable"}
}
let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser
#if SHARE
let root = home.appendingPathComponent("Library/Application Support/ChatterStudio")
let python = root.appendingPathComponent("runtime/bin/python")
let initialVoice = "Default voice"
let firstSettings = defaults
#elseif DEV
// Development builds never touch ~/ChatterStudio. They run the existing Python
// environment (read-only use) and keep all of their own data in a separate folder.
let root = home.appendingPathComponent("Library/Application Support/ChatterStudio-Dev")
let python = home.appendingPathComponent("chatterbox-mlx/bin/python")
let initialVoice = "Default voice"
let firstSettings = defaults
#else
let root = home.appendingPathComponent("ChatterStudio")
let python = home.appendingPathComponent("chatterbox-mlx/bin/python")
let initialVoice = "Will"
let firstSettings = defaults
#endif
func installed()->Bool{
 #if SHARE
 return fm.isExecutableFile(atPath:python.path) && fm.fileExists(atPath:root.appendingPathComponent("installed-v1").path)
 #else
 return fm.isExecutableFile(atPath:python.path)
 #endif
}
func lastSettings()->[Double] {
 if let a=UserDefaults.standard.array(forKey:"lastControls") as? [Double],a.count==8,
    a.indices.allSatisfy({ a[$0]>=knobs[$0].1 && a[$0]<=knobs[$0].2 }) {return a}
 return firstSettings
}
let voices = root.appendingPathComponent("voices")
let saved = root.appendingPathComponent("Audio/Saved")
let presetURL = root.appendingPathComponent("presets.json")
let voiceMetadataURL = root.appendingPathComponent("voice-metadata.json")
let defaults = [0.70,0.5,0.5,0.8,1,150,350,700]
let knobs:[(String,Double,Double,Double)] = [
("Native speaking speed",0.25,1.5,0.01),("Emotional exaggeration",0,2,0.05),("CFG guidance",0,1,0.05),("Temperature",0.1,1.5,0.05),("Pitch-preserving speed",0.25,1.5,0.01),("Comma",0,1500,25),("Sentence",0,3000,25),("Paragraph",0,5000,50)]
let advancedDefaults=[1.20,1.00,0.05]
func pauseExtraValues(_ key:String)->[Double]{pauseExtraClean(UserDefaults.standard.array(forKey:key) as? [Double])}
let advancedControls:[(String,Double,Double,Double,String)]=[
 ("Repetition penalty",1,1.6,0.05,"Raise slightly if the voice gets stuck repeating sounds."),
 ("Top P",0.5,1,0.01,"Lower to limit less likely variations in delivery."),
 ("Min P",0,0.3,0.01,"Raise to filter out unlikely sounds.")]
func advancedValues(_ key:String)->[Double]{
 guard let a=UserDefaults.standard.array(forKey:key) as? [Double], a.count==3,
  a.indices.allSatisfy({a[$0]>=advancedControls[$0].1 && a[$0]<=advancedControls[$0].2}) else{return advancedDefaults}
 return a
}
func library()->[String] {
 ["Default voice"] + ((try? fm.contentsOfDirectory(at:voices,includingPropertiesForKeys:nil)) ?? []).filter{$0.pathExtension=="wav"}.map{$0.deletingPathExtension().lastPathComponent}.sorted()
}
struct VoiceMetadata:Codable {var originalFilename:String;var tags:String;var favorite:Bool;var licenseNote:String}
struct ExplorerItem:Identifiable {let id=UUID();var url:URL;var originalFilename:String;var name:String;var tags="";var favorite=false;var licenseNote="";var duplicate=false}
struct RemoteVoice:Identifiable,Hashable {let id:String;let path:String;let size:Int?;var filename:String{URL(fileURLWithPath:path).lastPathComponent};var sourceURL:URL{URL(string:"https://huggingface.co/kyutai/tts-voices/resolve/main/"+path.addingPercentEncoding(withAllowedCharacters:.urlPathAllowed)!)!}}
struct HFEntry:Decodable {let path:String;let type:String;let size:Int?}
func loadVoiceMetadata()->[String:VoiceMetadata] {guard let d=try? Data(contentsOf:voiceMetadataURL),let m=try? JSONDecoder().decode([String:VoiceMetadata].self,from:d) else{return [:]};return m}
func saveVoiceMetadata(_ m:[String:VoiceMetadata]) {try? JSONEncoder().encode(m).write(to:voiceMetadataURL,options:.atomic)}
func sourceLicenseNote(_ url:URL)->String {let base=url.deletingPathExtension();for ext in ["txt","md","json"]{let u=base.appendingPathExtension(ext);if let d=try? Data(contentsOf:u),let s=String(data:d,encoding:.utf8),!s.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{return String(s.trimmingCharacters(in:.whitespacesAndNewlines).prefix(600))}};return ""}
func presets() throws -> [String:[Any]] {
 if !fm.fileExists(atPath:presetURL.path){return [:]}
 guard let p = try JSONSerialization.jsonObject(with:Data(contentsOf:presetURL)) as? [String:[Any]] else {throw CocoaError(.fileReadCorruptFile)}
 return p
}
func clean(_ s:String)->String {s.replacingOccurrences(of:"[^a-zA-Z0-9 _-]",with:"",options:.regularExpression).trimmingCharacters(in:.whitespaces)}
struct VoiceImpact {
 let id:String
 let presetNames:[String]
 let roles:[String]
 let casts:[String:Casting]
 let original:[String:[Any]]
 init(_ id:String)throws{
  self.id=id
  let p=try presets()
  original=p
  presetNames=p.keys.filter{p[$0]?.first as? String == id}.sorted()
  var matched=[String:Casting](), found=[String]()
  for (k,v) in UserDefaults.standard.dictionaryRepresentation() where k.hasPrefix("cast.") {
   guard let d=v as? Data else{continue}
   let c=try JSONDecoder().decode(Casting.self,from:d)
   let affected=c.voices.keys.filter{c.voices[$0]==id} + (c.lineVoices ?? [:]).compactMap{$0.value==id ? "Line \($0.key+1)":nil}
   if !affected.isEmpty {matched[k]=c;found+=affected}
  }
  casts=matched;roles=found.sorted()
 }
 func remove(replacement:String)throws{
  guard id != "Default voice",id != replacement,library().contains(id),library().contains(replacement) else{throw CocoaError(.fileNoSuchFile)}
  var next=original
  for k in presetNames {next[k]?[0]=replacement}
  var encoded=[String:Data]()
  for (k,var c) in casts {
   c.lineVoices=c.lineVoices?.mapValues{$0==id ? replacement:$0}
   c.voices=c.voices.mapValues{$0==id ? replacement:$0}
   encoded[k]=try JSONEncoder().encode(c)
  }
  let url=voices.appendingPathComponent(id+".wav")
  let backup=presetNames.isEmpty ? nil:try Data(contentsOf:presetURL)
  if backup != nil {try JSONSerialization.data(withJSONObject:next).write(to:presetURL,options:.atomic)}
  do {try fm.trashItem(at:url,resultingItemURL:nil)}
  catch {try backup?.write(to:presetURL,options:.atomic);throw error}
  for (k,d) in encoded {UserDefaults.standard.set(d,forKey:k)}
 }
}
func installVoice(_ tmp:URL,_ title:String,replacing old:String?)throws->String{
 var id=old ?? String(clean(title).prefix(95))
 if old==nil && (id.isEmpty || fm.fileExists(atPath:voices.appendingPathComponent(id+".wav").path)) {id="Recording-"+UUID().uuidString}
 let url=voices.appendingPathComponent(id+".wav")
 guard id != "Default voice" else{throw CocoaError(.fileWriteInvalidFileName)}
 if old != nil {
  guard library().contains(id) else{throw CocoaError(.fileNoSuchFile)}
  let staged=voices.appendingPathComponent("."+UUID().uuidString+".tmp")
  try fm.copyItem(at:tmp,to:staged)
  defer {try? fm.removeItem(at:staged)}
  var trashed:NSURL?
  try fm.trashItem(at:url,resultingItemURL:&trashed)
  do{try fm.moveItem(at:staged,to:url)}
  catch{if let prior=trashed {try fm.moveItem(at:prior as URL,to:url)};throw error}
 }else{try fm.copyItem(at:tmp,to:url)}
 return id
}

func manuscript(_ url:URL) throws -> String {
 let kind:NSAttributedString.DocumentType
 switch url.pathExtension.lowercased(){
 case "docx": kind = .officeOpenXML
 case "doc": kind = .docFormat
 case "rtf": kind = .rtf
 default: kind = .plain
 }
 let content=try NSAttributedString(url:url,options:[.documentType:kind],documentAttributes:nil).string
 return content.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n").replacingOccurrences(of:"\u{fffc}",with:"").trimmingCharacters(in:.whitespacesAndNewlines)
}

// MARK: WordImport begin
// Pure Foundation. Reads a .docx (a zip of XML files) into structure, builds narration text from it,
// and finds likely chapters. The original file is never modified. Tested by dev-support/tests/run_word_import_tests.sh.

struct DocRun:Codable,Equatable {
 var text:String
 var bold=false
 var italic=false
 var underline=false
}
enum DocBlockKind:String,Codable {case heading,paragraph,listItem,sceneBreak,pageBreak}
struct DocBlock:Codable,Equatable {
 var kind:DocBlockKind
 var level=0            // heading level (0 = Title), list indent level
 var style=""           // Word style id, kept for reference
 var alignment=""       // left, center, right, both
 var leftIndent=0       // twips (1/20 point)
 var firstLine=0        // twips; negative = hanging
 var marker=""          // list bullet or number; never read aloud
 var runs=[DocRun]()
 var text:String {runs.map{$0.text}.joined()}
}
struct ChapterMark:Codable,Equatable,Identifiable {
 var id=UUID()
 var title:String
 var start:Int          // UTF-16 offset of the chapter line in the narration text
 var source:String      // style, pattern, page break, manual
 var confidence:String  // high, medium, low, you
 var included=true
}
struct RevealRequest:Equatable {
 let token:Int
 let range:NSRange
}
enum WordImportError:Error,LocalizedError {
 case notDocx,missingDocument,tooLarge,badXML,empty
 var errorDescription:String? {
  switch self {
  case .notDocx: return "not a Word .docx file"
  case .missingDocument: return "the document body could not be found"
  case .tooLarge: return "the document is too large"
  case .badXML: return "the document XML could not be read"
  case .empty: return "no readable text"
  }
 }
}

func xmlLocal(_ name:String)->String {
 if let i=name.lastIndex(of:":") {return String(name[name.index(after:i)...])}
 return name
}
func xmlAttr(_ dict:[String:String],_ key:String)->String? {
 for (k,v) in dict where k==key || k.hasSuffix(":"+key) {return v}
 return nil
}
func xmlOn(_ dict:[String:String])->Bool {
 guard let v=xmlAttr(dict,"val")?.lowercased() else {return true}
 return !(v=="0" || v=="false" || v=="off" || v=="none")
}

final class StyleParser:NSObject,XMLParserDelegate {
 var names=[String:String]()
 var numIds=[String:String]()
 var outline=[String:Int]()
 private var current:String?
 private var inPPr=false
 func parser(_ parser:XMLParser,didStartElement elementName:String,namespaceURI:String?,qualifiedName qName:String?,attributes attributeDict:[String:String]=[:]) {
  switch xmlLocal(elementName) {
  case "style": current=xmlAttr(attributeDict,"styleId")
  case "name": if let c=current,let v=xmlAttr(attributeDict,"val") {names[c]=v}
  case "pPr": inPPr=true
  case "numId": if inPPr,let c=current,let v=xmlAttr(attributeDict,"val") {numIds[c]=v}
  case "outlineLvl": if inPPr,let c=current,let v=xmlAttr(attributeDict,"val"),let n=Int(v) {outline[c]=n}
  default: break
  }
 }
 func parser(_ parser:XMLParser,didEndElement elementName:String,namespaceURI:String?,qualifiedName qName:String?) {
  switch xmlLocal(elementName) {
  case "style": current=nil
  case "pPr": inPPr=false
  default: break
  }
 }
}

final class NumberingParser:NSObject,XMLParserDelegate {
 var formats=[String:[Int:String]]()   // abstractNumId -> level -> numFmt
 var nums=[String:String]()            // numId -> abstractNumId
 private var abstractId:String?
 private var level:Int?
 private var numId:String?
 func parser(_ parser:XMLParser,didStartElement elementName:String,namespaceURI:String?,qualifiedName qName:String?,attributes attributeDict:[String:String]=[:]) {
  switch xmlLocal(elementName) {
  case "abstractNum": abstractId=xmlAttr(attributeDict,"abstractNumId")
  case "lvl": level=Int(xmlAttr(attributeDict,"ilvl") ?? "")
  case "numFmt":
   if let a=abstractId,let l=level,let v=xmlAttr(attributeDict,"val") {
    var table=formats[a] ?? [:]
    table[l]=v
    formats[a]=table
   }
  case "num": numId=xmlAttr(attributeDict,"numId")
  case "abstractNumId": if let n=numId,let v=xmlAttr(attributeDict,"val") {nums[n]=v}
  default: break
  }
 }
 func parser(_ parser:XMLParser,didEndElement elementName:String,namespaceURI:String?,qualifiedName qName:String?) {
  switch xmlLocal(elementName) {
  case "abstractNum": abstractId=nil
  case "lvl": level=nil
  case "num": numId=nil
  default: break
  }
 }
}

func cleanRunText(_ s:String)->String {
 var t=s.replacingOccurrences(of:"\u{00A0}",with:" ")
 for z in ["\u{200B}","\u{200C}","\u{200D}","\u{FEFF}","\u{00AD}"] {t=t.replacingOccurrences(of:z,with:"")}
 return t.replacingOccurrences(of:"[ \\t]{2,}",with:" ",options:.regularExpression)
}
func isSceneBreakText(_ text:String)->Bool {
 let s=text.filter{!$0.isWhitespace}
 if s.isEmpty {return false}
 let lower=text.lowercased().trimmingCharacters(in:.whitespaces)
 if ["[scene break]","scene break","[break]","(scene break)","[section break]"].contains(lower) {return true}
 let symbols=Set("*#~_-–—=•·⁂✦✧❖§")
 guard s.count<=15, s.allSatisfy({symbols.contains($0)}) else {return false}
 let strong=Set("*#~⁂✦✧❖§•")
 return s.count>=3 || s.contains(where:{strong.contains($0)})
}

final class DocumentParser:NSObject,XMLParserDelegate {
 let styleNames:[String:String]
 let styleNum:[String:String]
 let styleOutline:[String:Int]
 let numFormats:[String:[Int:String]]
 let nums:[String:String]
 var blocks=[DocBlock]()
 private var skipDepth=0
 private var delDepth=0
 private var inPPr=false,inRun=false,inText=false
 private var style="",align="",numId="",marker=""
 private var left=0,first=0,ilvl=0,outline = -1
 private var pageBreakBefore=false,sectionBreakAfter=false
 private var runs=[DocRun]()
 private var bold=false,italic=false,underline=false
 private var buffer=""
 private var counters=[String:[Int]]()

 init(styles:StyleParser,numbering:NumberingParser) {
  styleNames=styles.names;styleNum=styles.numIds;styleOutline=styles.outline
  numFormats=numbering.formats;nums=numbering.nums
  super.init()
 }
 private func resetParagraph() {
  style="";align="";numId="";left=0;first=0;ilvl=0;outline = -1
  pageBreakBefore=false;sectionBreakAfter=false;runs=[]
 }
 private func flushRun() {
  if !buffer.isEmpty {runs.append(DocRun(text:buffer,bold:bold,italic:italic,underline:underline))}
  buffer=""
 }
 private func addPageBreak() {
  if blocks.last?.kind != .pageBreak && !blocks.isEmpty {blocks.append(DocBlock(kind:.pageBreak))}
 }
 private func headingLevel()->Int? {
  let name=(styleNames[style] ?? style).lowercased().replacingOccurrences(of:" ",with:"")
  if name=="title" {return 0}
  if name.contains("chapter") && !name.contains("text") && !name.contains("char") {return 1}
  if name.hasPrefix("heading"),let n=Int(name.dropFirst(7)),n>=1,n<=9 {return n}
  if outline>=0 && outline<=8 {return outline+1}
  if let o=styleOutline[style],o>=0,o<=8 {return o+1}
  return nil
 }
 private func emitParagraph() {
  var cleaned=[DocRun]()
  for r in runs {
   let t=cleanRunText(r.text)
   if t.isEmpty {continue}
   if var last=cleaned.last,last.bold==r.bold,last.italic==r.italic,last.underline==r.underline {
    last.text+=t;cleaned[cleaned.count-1]=last
   } else {cleaned.append(DocRun(text:t,bold:r.bold,italic:r.italic,underline:r.underline))}
  }
  runs=[]
  while let f=cleaned.first {
   let t=String(f.text.drop(while:{$0.isWhitespace}))
   if t.isEmpty {cleaned.removeFirst()} else {cleaned[0].text=t;break}
  }
  while let l=cleaned.last {
   var t=l.text
   while let c=t.last,c.isWhitespace {t.removeLast()}
   if t.isEmpty {cleaned.removeLast()} else {cleaned[cleaned.count-1].text=t;break}
  }
  guard !cleaned.isEmpty else {return}
  let text=cleaned.map{$0.text}.joined()
  if pageBreakBefore {addPageBreak()}
  var block=DocBlock(kind:.paragraph)
  block.style=style
  block.alignment=align=="start" ? "left" : (align=="end" ? "right" : align)
  block.leftIndent=left;block.firstLine=first;block.runs=cleaned
  let heading=headingLevel()
  // A paragraph is a list item if it, or its style, carries a real list number (0 means "no list").
  let listId = numId != "" ? numId : (styleNum[style] ?? "")
  let list=listId != "" && listId != "0"
  if isSceneBreakText(text) {
   block.kind = .sceneBreak
  } else if let h=heading {
   block.kind = .heading;block.level=h
  } else if list {
   block.kind = .listItem;block.level=ilvl
   let abstract=nums[listId] ?? ""
   let format=numFormats[abstract]?[ilvl] ?? "decimal"
   if format=="bullet" || format=="none" {
    block.marker="•"
   } else {
    var c=counters[listId] ?? Array(repeating:0,count:10)
    let l=min(max(ilvl,0),9)
    c[l]+=1
    if l<9 {for k in (l+1)..<10 {c[k]=0}}
    counters[listId]=c
    block.marker="\(c[l])."
   }
  }
  blocks.append(block)
 }
 private func breakPageInside() {
  flushRun();emitParagraph();addPageBreak()
 }

 func parser(_ parser:XMLParser,didStartElement elementName:String,namespaceURI:String?,qualifiedName qName:String?,attributes attributeDict:[String:String]=[:]) {
  let name=xmlLocal(elementName)
  if name=="txbxContent" {skipDepth+=1;return}
  if skipDepth>0 {return}
  switch name {
  case "p": resetParagraph();buffer="";inRun=false;inText=false
  case "pPr": inPPr=true
  case "pStyle": if inPPr {style=xmlAttr(attributeDict,"val") ?? ""}
  case "jc": if inPPr {align=xmlAttr(attributeDict,"val") ?? ""}
  case "ind":
   if inPPr {
    left=Int(xmlAttr(attributeDict,"left") ?? xmlAttr(attributeDict,"start") ?? "0") ?? 0
    if let f=xmlAttr(attributeDict,"firstLine"),let n=Int(f) {first=n}
    else if let h=xmlAttr(attributeDict,"hanging"),let n=Int(h) {first = -n}
   }
  case "ilvl": if inPPr {ilvl=Int(xmlAttr(attributeDict,"val") ?? "0") ?? 0}
  case "numId": if inPPr {numId=xmlAttr(attributeDict,"val") ?? ""}
  case "outlineLvl": if inPPr {outline=Int(xmlAttr(attributeDict,"val") ?? "-1") ?? -1}
  case "pageBreakBefore": if inPPr && xmlOn(attributeDict) {pageBreakBefore=true}
  case "sectPr": if inPPr {sectionBreakAfter=true}
  case "r": inRun=true;bold=false;italic=false;underline=false
  case "b": if inRun {bold=xmlOn(attributeDict)}
  case "i": if inRun {italic=xmlOn(attributeDict)}
  case "u": if inRun {underline=xmlOn(attributeDict)}
  case "t": if inRun && delDepth==0 {inText=true}
  case "tab": if inRun && delDepth==0 {buffer+=" "}
  case "noBreakHyphen": if inRun && delDepth==0 {buffer+="-"}
  case "cr": if inRun && delDepth==0 {buffer+="\n"}
  case "br":
   if inRun && delDepth==0 {
    let type=xmlAttr(attributeDict,"type")
    if type=="page" {breakPageInside()}
    else if type==nil || type=="textWrapping" {buffer+="\n"}
   }
  case "del","moveFrom": delDepth+=1
  default: break
  }
 }
 func parser(_ parser:XMLParser,didEndElement elementName:String,namespaceURI:String?,qualifiedName qName:String?) {
  let name=xmlLocal(elementName)
  if name=="txbxContent" {skipDepth-=1;return}
  if skipDepth>0 {return}
  switch name {
  case "pPr": inPPr=false
  case "r": flushRun();inRun=false
  case "t": inText=false
  case "del","moveFrom": if delDepth>0 {delDepth-=1}
  case "p":
   flushRun();emitParagraph()
   if sectionBreakAfter {addPageBreak()}
   resetParagraph()
  default: break
  }
 }
 func parser(_ parser:XMLParser,foundCharacters string:String) {
  if skipDepth==0 && inText && delDepth==0 {buffer+=string}
 }}

func readZipPart(_ url:URL,_ part:String) throws -> Data? {
 let p=Process(),out=Pipe()
 p.executableURL=URL(fileURLWithPath:"/usr/bin/unzip")
 p.arguments=["-p",url.path,part]
 p.standardOutput=out
 p.standardError=FileHandle.nullDevice
 try p.run()
 let data=out.fileHandleForReading.readDataToEndOfFile()
 p.waitUntilExit()
 if p.terminationStatus != 0 {return nil}
 if data.count>80_000_000 {throw WordImportError.tooLarge}
 return data
}
func runXML(_ delegate:XMLParserDelegate,_ data:Data)->Bool {
 let x=XMLParser(data:data)
 x.delegate=delegate
 x.shouldResolveExternalEntities=false
 return x.parse()
}

let chapterWordList="one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|final|last"
let chapterNumbered=try! NSRegularExpression(pattern:"^(chapter|part|book|section)\\s+([0-9]+|[ivxlcdm]+|(?:"+chapterWordList+")(?:[\\s-]+(?:"+chapterWordList+"))*)\\b[\\s.:–—-]*.{0,60}$",options:[.caseInsensitive])
let chapterNamed=try! NSRegularExpression(pattern:"^(prologue|epilogue|preface|foreword|introduction|afterword|acknowledg(?:e)?ments|interlude|appendix)\\b[\\s.:–—-]*.{0,60}$",options:[.caseInsensitive])
func looksLikeChapterTitle(_ text:String)->Bool {
 let t=text.trimmingCharacters(in:.whitespacesAndNewlines)
 if t.isEmpty || t.count>60 {return false}
 if t.hasSuffix(".") && t.split(separator:" ").count>=6 {return false}
 let range=NSRange(location:0,length:(t as NSString).length)
 return chapterNumbered.firstMatch(in:t,range:range) != nil || chapterNamed.firstMatch(in:t,range:range) != nil
}
func detectChapters(inPlainText text:String)->[ChapterMark] {
 var marks=[ChapterMark]()
 var offset=0
 for line in text.components(separatedBy:"\n") {
  let t=line.trimmingCharacters(in:.whitespaces)
  if looksLikeChapterTitle(t) {
   let lead=line.utf16.count-String(line.drop(while:{$0==" " || $0=="\t"})).utf16.count
   marks.append(ChapterMark(title:t,start:offset+lead,source:"pattern",confidence:"medium"))
  }
  offset+=line.utf16.count+1
 }
 return marks
}
func buildNarration(_ blocks:[DocBlock])->(String,[ChapterMark]) {
 let r=buildNarrationFull(blocks)
 return (r.0,r.1)
}
// Also returns the offset of every scene break (the blank line that stands in for it) in the narration text.
func buildNarrationFull(_ blocks:[DocBlock])->(String,[ChapterMark],[Int]) {
 var scenes=[Int]()
 var out=""
 var length=0
 var chapters=[ChapterMark]()
 var lowCandidates=[ChapterMark]()
 var pendingBreak=false
 let levels=blocks.filter{$0.kind == .heading && $0.level>=1}.map{$0.level}
 let chapterLevel=levels.min() ?? 0
 for b in blocks {
  switch b.kind {
  case .pageBreak: pendingBreak=true
  case .sceneBreak:
   if !out.isEmpty && !out.hasSuffix("\n\n") {scenes.append(length);out+="\n";length+=1}
  default:
   let text=b.text.trimmingCharacters(in:.whitespacesAndNewlines)
   if text.isEmpty {continue}
   if b.kind == .heading && b.level>=1 && b.level==chapterLevel {
    chapters.append(ChapterMark(title:text,start:length,source:"style",confidence:"high"))
   } else if b.kind != .listItem && looksLikeChapterTitle(text) {
    chapters.append(ChapterMark(title:text,start:length,source:"pattern",confidence:"medium"))
   } else if pendingBreak && b.kind != .listItem && text.count<=60 && text.split(separator:" ").count<=8,
             let last=text.last, !".,;:!?…".contains(last),
             b.alignment=="center" || (!b.runs.isEmpty && b.runs.allSatisfy({$0.bold})) {
    lowCandidates.append(ChapterMark(title:text,start:length,source:"page break",confidence:"low"))
   }
   out+=text+"\n"
   length+=text.utf16.count+1
   pendingBreak=false
  }
 }
 if chapters.isEmpty {chapters=lowCandidates}
 let finalText=out.trimmingCharacters(in:.whitespacesAndNewlines)
 return (finalText,chapters,scenes.filter{$0<finalText.utf16.count})
}
func importWord(_ url:URL) throws -> (blocks:[DocBlock],text:String,chapters:[ChapterMark],scenes:[Int]) {
 guard url.pathExtension.lowercased()=="docx" else {throw WordImportError.notDocx}
 let handle=try FileHandle(forReadingFrom:url)
 let magic=handle.readData(ofLength:4)
 try? handle.close()
 guard magic==Data([0x50,0x4B,0x03,0x04]) else {throw WordImportError.notDocx}
 guard let body=try readZipPart(url,"word/document.xml") else {throw WordImportError.missingDocument}
 let styles=StyleParser()
 if let d=try readZipPart(url,"word/styles.xml") {_=runXML(styles,d)}
 let numbering=NumberingParser()
 if let d=try readZipPart(url,"word/numbering.xml") {_=runXML(numbering,d)}
 let parser=DocumentParser(styles:styles,numbering:numbering)
 guard runXML(parser,body) else {throw WordImportError.badXML}
 let built=buildNarrationFull(parser.blocks)
 guard !built.0.isEmpty else {throw WordImportError.empty}
 return (parser.blocks,built.0,built.1,built.2)
}
// MARK: WordImport end

// Sidecar for the current Word import: the original structure and chapter list, kept apart from the narration text.
struct ImportRecord:Codable {
 var version=1
 var sourceName:String
 var importedAt:Date
 var textKey:String
 var blocks:[DocBlock]
 var chapters:[ChapterMark]
 var sceneBreaks:[Int]?
}
let importRecordURL = root.appendingPathComponent("current-import.json")
func saveImportRecord(_ r:ImportRecord) {
 let e=JSONEncoder();e.dateEncodingStrategy = .iso8601
 if let d=try? e.encode(r) {try? d.write(to:importRecordURL,options:.atomic)}
}
func loadImportRecord()->ImportRecord? {
 guard let d=try? Data(contentsOf:importRecordURL) else {return nil}
 let dec=JSONDecoder();dec.dateDecodingStrategy = .iso8601
 return try? dec.decode(ImportRecord.self,from:d)
}

// MARK: Pronunciation begin
// Pronunciation dictionary and context-aware heteronym handling.
// The manuscript text is never changed. Respellings are applied only to the text sent to the voice engine.

enum SenseChoice:String,Codable{case a,b,leave}
enum HeteronymMode:String,Codable,CaseIterable{case auto,autoA,autoB,alwaysA,alwaysB,off}

struct PronEntry:Codable,Identifiable,Equatable{
 var id=UUID()
 var word:String
 var spoken:String
 var enabled=true
 var matchCase=false
}
struct HeteronymSetting:Codable,Identifiable,Equatable{
 var word:String
 var mode:HeteronymMode = .auto
 var aLabel:String
 var aSpoken:String
 var bLabel:String
 var bSpoken:String
 var id:String{word}
}
struct OccurrenceOverride:Codable,Identifiable,Equatable{
 var id=UUID()
 var word:String
 var context:String
 var choice:SenseChoice
}
func defaultHeteronyms()->[HeteronymSetting]{[
 HeteronymSetting(word:"read",aLabel:"past tense (rhymes with red)",aSpoken:"red",bLabel:"present tense (rhymes with reed)",bSpoken:"reed"),
 HeteronymSetting(word:"lead",aLabel:"to guide, or the front position (leed)",aSpoken:"leed",bLabel:"the metal, or pencil lead (led)",bSpoken:"led"),
 HeteronymSetting(word:"close",aLabel:"to shut (cloze)",aSpoken:"cloze",bLabel:"near (as written)",bSpoken:""),
 HeteronymSetting(word:"wind",aLabel:"to turn or coil (wined)",aSpoken:"wined",bLabel:"moving air (as written)",bSpoken:"")
]}
struct PronunciationBook:Codable,Equatable{
 var version=2
 var enabled=true
 var entries=[PronEntry]()
 var heteronyms=defaultHeteronyms()
 var overrides=[OccurrenceOverride]()
}

// Older saved settings used a respelling for the near sense of "close" that the voice misread.
func pronMigrate(_ book:PronunciationBook)->PronunciationBook{
 var b=book
 if b.version<2{
  if let i=b.heteronyms.firstIndex(where:{$0.word=="close"}),b.heteronyms[i].bSpoken=="clohss"{
   b.heteronyms[i].bSpoken=""
   b.heteronyms[i].bLabel="near (as written)"
  }
  b.version=2
 }
 return b
}

struct PronRule:Codable{
 var s:String
 var prev:[String]?
 var prev2:[String]?
 var next:[String]?
 var near:[String]?
 var start:Bool?
}
let pronRulesJSON = #"""
{
"read":[
{
"s":"A",
"prev":[
"had",
"has",
"have",
"having",
"was",
"were",
"been",
"i've",
"you've",
"we've",
"they've",
"hadn't",
"hasn't",
"haven't",
"wasn't",
"weren't"
]
},
{
"s":"A",
"prev":[
"not"
],
"prev2":[
"had",
"has",
"have",
"was",
"were"
]
},
{
"s":"B",
"prev":[
"not"
],
"prev2":[
"do",
"does",
"did",
"will",
"would",
"can",
"could",
"should",
"must",
"may",
"might",
"shall",
"to"
]
},
{
"s":"B",
"prev":[
"to",
"will",
"would",
"can",
"could",
"should",
"must",
"may",
"might",
"shall",
"please",
"let's",
"lets",
"don't",
"dont",
"doesn't",
"doesnt",
"didn't",
"didnt",
"won't",
"wont",
"can't",
"cant",
"cannot",
"couldn't",
"couldnt",
"wouldn't",
"wouldnt",
"shouldn't",
"shouldnt",
"mustn't",
"mustnt",
"did",
"do",
"does"
]
},
{
"s":"B",
"prev":[
"is",
"are",
"am",
"be",
"being"
]
},
{
"s":"B",
"prev":[
"i",
"you",
"he",
"she",
"it",
"we",
"they"
],
"prev2":[
"did",
"do",
"does",
"will",
"would",
"can",
"could",
"should",
"must",
"may",
"might",
"shall"
]
},
{
"s":"A",
"prev":[
"he",
"she",
"it"
]
},
{
"s":"A",
"prev":[
"well",
"widely"
]
},
{
"s":"B",
"prev":[
"good",
"great",
"quick",
"easy",
"fun",
"light",
"long",
"short",
"hard",
"fast",
"slow",
"fascinating",
"compelling",
"interesting",
"enjoyable",
"real",
"worthwhile",
"terrific",
"wonderful",
"fine",
"nice",
"rewarding"
],
"prev2":[
"a",
"an",
"such",
"what"
]
},
{
"s":"A",
"near":[
"yesterday",
"ago",
"earlier",
"previously",
"already"
]
},
{
"s":"B",
"prev":[
"i",
"you",
"we",
"they"
],
"near":[
"every",
"daily",
"often",
"usually",
"always",
"tomorrow",
"sometimes",
"regularly",
"weekly",
"nightly",
"each"
]
},
{
"s":"B",
"prev":[
"often",
"usually",
"always",
"sometimes",
"regularly"
],
"prev2":[
"i",
"you",
"we",
"they"
]
},
{
"s":"B",
"start":true,
"next":[
"the",
"a",
"an",
"my",
"this",
"that",
"these",
"those",
"it",
"on",
"aloud",
"more",
"about",
"out",
"carefully",
"each",
"every",
"your",
"his",
"her",
"their",
"our",
"any",
"some",
"all",
"one",
"along",
"them",
"me",
"us",
"chapter",
"page"
]
}
],
"lead":[
{
"s":"A",
"prev":[
"to",
"will",
"would",
"can",
"could",
"should",
"must",
"may",
"might",
"shall",
"please",
"let's",
"lets",
"don't",
"dont",
"doesn't",
"doesnt",
"didn't",
"didnt",
"won't",
"wont",
"can't",
"cant",
"cannot",
"couldn't",
"couldnt",
"wouldn't",
"wouldnt",
"shouldn't",
"shouldnt",
"mustn't",
"mustnt",
"did",
"do",
"does"
]
},
{
"s":"A",
"prev":[
"not"
],
"prev2":[
"do",
"does",
"did",
"will",
"would",
"can",
"could",
"should",
"must",
"may",
"might",
"shall",
"to"
]
},
{
"s":"B",
"next":[
"pipe",
"pipes",
"paint",
"poisoning",
"poison",
"weights",
"weight",
"bullet",
"bullets",
"shot",
"balloon",
"balloons",
"apron",
"aprons",
"foot",
"footed",
"free",
"lined",
"crystal",
"glass",
"sinker",
"sinkers",
"solder",
"ore",
"mine",
"mines",
"smelter",
"smelting",
"battery",
"batteries",
"acid",
"plate",
"plates",
"sheeting",
"roof",
"roofs",
"contamination",
"exposure",
"levels",
"based",
"bars",
"bar",
"ingot",
"ingots",
"soldier",
"soldiers",
"tipped",
"fumes",
"dust",
"pigment",
"pigments",
"shielding",
"glaze",
"weighted",
"coffin",
"coffins",
"seal",
"seals",
"slug",
"slugs",
"pellets",
"pellet"
]
},
{
"s":"A",
"next":[
"singer",
"role",
"roles",
"actor",
"actress",
"story",
"stories",
"character",
"characters",
"guitar",
"guitarist",
"vocalist",
"vocals",
"vocal",
"time",
"detective",
"investigator",
"author",
"authors",
"designer",
"engineer",
"developer",
"counsel",
"generation",
"paragraph",
"sentence",
"article",
"news",
"dancer",
"dancers",
"performer",
"editor",
"producer",
"teacher",
"scientist",
"researcher",
"candidate",
"candidates",
"pastor",
"negotiator",
"prosecutor",
"architect",
"programmer",
"sponsor",
"sponsors",
"investor",
"investors",
"agency",
"agencies",
"organization",
"magnet",
"magnets",
"capture"
]
},
{
"s":"B",
"prev":[
"pencil",
"of",
"toxic"
]
},
{
"s":"A",
"next":[
"us",
"them",
"him",
"her",
"me",
"you",
"to",
"astray",
"the",
"on",
"off",
"out",
"his",
"their",
"our",
"my",
"your"
]
},
{
"s":"A",
"prev":[
"the",
"a",
"an",
"his",
"her",
"their",
"its",
"my",
"our",
"your",
"big",
"small",
"slim",
"early",
"narrow",
"commanding",
"clear",
"wide",
"comfortable",
"healthy",
"slight",
"take",
"taking",
"took"
]
},
{
"s":"B",
"near":[
"metal",
"toxic",
"poisoning",
"pipes",
"paint",
"element",
"atomic",
"periodic",
"mercury",
"zinc",
"tin",
"copper",
"iron",
"silver",
"bullets",
"heavy",
"weights"
]
}
],
"close":[
{
"s":"A",
"prev":[
"the",
"a",
"at",
"by"
],
"next":[
"of"
]
},
{
"s":"B",
"next":[
"to",
"by",
"together",
"enough",
"friends",
"friend",
"call",
"calls",
"relative",
"relatives",
"family",
"ally",
"allies",
"race",
"quarters",
"range",
"second",
"attention",
"inspection",
"examination",
"scrutiny",
"proximity",
"contact",
"companion",
"confidant",
"confidante",
"resemblance",
"connection",
"bond",
"bonds",
"ties",
"shave",
"margin",
"quarter",
"knit",
"cropped"
]
},
{
"s":"A",
"prev":[
"to",
"will",
"would",
"can",
"could",
"should",
"must",
"may",
"might",
"shall",
"please",
"let's",
"lets",
"don't",
"dont",
"doesn't",
"doesnt",
"didn't",
"didnt",
"won't",
"wont",
"can't",
"cant",
"cannot",
"couldn't",
"couldnt",
"wouldn't",
"wouldnt",
"shouldn't",
"shouldnt",
"mustn't",
"mustnt",
"did",
"do",
"does"
]
},
{
"s":"A",
"prev":[
"not"
],
"prev2":[
"do",
"does",
"did",
"will",
"would",
"can",
"could",
"should",
"must",
"may",
"might",
"shall",
"to"
]
},
{
"s":"B",
"prev":[
"so",
"too",
"very",
"quite",
"how",
"as",
"stay",
"stayed",
"stays",
"staying",
"stood",
"stand",
"stands",
"sat",
"sit",
"held",
"hold",
"holds",
"holding",
"kept",
"keep",
"keeps",
"keeping",
"get",
"got",
"gets",
"getting",
"came",
"come",
"comes",
"coming",
"drew",
"draw",
"draws",
"drawing",
"move",
"moved",
"moves",
"moving",
"followed",
"follow",
"follows",
"following",
"looked",
"look",
"looks",
"looking",
"watched",
"watch",
"watches",
"watching",
"lean",
"leaned",
"leans",
"leaning",
"walked",
"walk",
"walks",
"walking",
"stepped",
"step",
"steps",
"stepping",
"hovered",
"hover",
"hovers",
"pressed",
"press",
"presses",
"pressing",
"snuggled",
"huddled",
"stuck",
"sticks",
"sticking",
"up",
"from",
"real",
"really",
"pretty",
"extremely",
"uncomfortably",
"dangerously",
"unbearably",
"fairly",
"rather",
"comfortably",
"awfully",
"terribly"
]
},
{
"s":"A",
"start":true,
"next":[
"the",
"a",
"an",
"your",
"my",
"his",
"her",
"their",
"it",
"them",
"him",
"us",
"up",
"down",
"off",
"out",
"all",
"this",
"that",
"these",
"those",
"every",
"each",
"our",
"its",
"both",
"one"
]
},
{
"s":"A",
"next":[
"the",
"a",
"an",
"your",
"my",
"his",
"her",
"their",
"it",
"them",
"him",
"us",
"this",
"that",
"these",
"those",
"our",
"its",
"up",
"down",
"off",
"out",
"shop",
"store",
"account",
"deal",
"door",
"doors",
"window",
"windows",
"gate",
"gates",
"lid",
"book",
"books",
"eyes",
"eye",
"mouth",
"curtains",
"drawer",
"case",
"file",
"tab",
"tabs",
"app"
]
}
],
"wind":[
{
"s":"B",
"prev":[
"the",
"a",
"an",
"of",
"strong",
"cold",
"north",
"south",
"east",
"west",
"gust",
"gusts",
"gentle",
"howling",
"icy",
"fierce",
"biting",
"chill",
"chilly",
"warm",
"cool",
"high",
"heavy",
"light",
"fresh",
"favorable",
"tail",
"head",
"cross",
"solar",
"against",
"any",
"no",
"some",
"this",
"that"
]
},
{
"s":"B",
"next":[
"blew",
"blows",
"blowing",
"howled",
"howls",
"howling",
"chime",
"chimes",
"farm",
"farms",
"turbine",
"turbines",
"power",
"speed",
"gust",
"gusts",
"shifted",
"picked",
"died",
"rose",
"swept",
"whipped",
"rustled",
"carried",
"whistled",
"whispered",
"tore",
"tugged",
"pulled",
"pushed",
"buffeted",
"stirred",
"stilled",
"screamed",
"moaned",
"sock",
"mill",
"mills",
"instrument",
"instruments",
"energy",
"tunnel",
"burn",
"chill",
"shear",
"direction"
]
},
{
"s":"A",
"prev":[
"to",
"will",
"would",
"can",
"could",
"should",
"must",
"may",
"might",
"shall",
"please",
"let's",
"lets",
"don't",
"dont",
"doesn't",
"doesnt",
"didn't",
"didnt",
"won't",
"wont",
"can't",
"cant",
"cannot",
"couldn't",
"couldnt",
"wouldn't",
"wouldnt",
"shouldn't",
"shouldnt",
"mustn't",
"mustnt",
"did",
"do",
"does"
]
},
{
"s":"A",
"prev":[
"not"
],
"prev2":[
"do",
"does",
"did",
"will",
"would",
"can",
"could",
"should",
"must",
"may",
"might",
"shall",
"to"
]
},
{
"s":"A",
"next":[
"up",
"down",
"back",
"around",
"along",
"off",
"out",
"its",
"his",
"her",
"their",
"my",
"your",
"our",
"it",
"them",
"the"
]
},
{
"s":"B",
"near":[
"rain",
"storm",
"gale",
"breeze",
"weather",
"sail",
"sails",
"sailing",
"hurricane",
"tornado",
"snow",
"cold",
"chill",
"cloud",
"clouds",
"trees",
"leaves",
"waves",
"sea",
"ocean"
]
}
]
}
"""#
let pronRuleTable:[String:[PronRule]] = {
 guard let d=pronRulesJSON.data(using:.utf8),let t=try? JSONDecoder().decode([String:[PronRule]].self,from:d) else{return [:]}
 return t
}()

struct PronToken{
 var low:String
 var range:NSRange
 var sentence:Int
}
func pronTokens(_ text:String)->[PronToken]{
 guard let re=try? NSRegularExpression(pattern:"\\p{L}+(?:['’]\\p{L}+)*") else{return []}
 let ns=text as NSString
 let boundary=CharacterSet(charactersIn:".!?;:\n\r—–\"“”‘’'()[]…")
 var out=[PronToken](),sentence=0,last=0
 for m in re.matches(in:text,range:NSRange(location:0,length:ns.length)){
  if m.range.location>last{
   let gap=ns.substring(with:NSRange(location:last,length:m.range.location-last))
   if gap.rangeOfCharacter(from:boundary) != nil {sentence+=1}
  }
  let w=ns.substring(with:m.range).lowercased().replacingOccurrences(of:"’",with:"'")
  out.append(PronToken(low:w,range:m.range,sentence:sentence))
  last=m.range.location+m.range.length
 }
 return out
}
func pronNeighbour(_ toks:[PronToken],_ i:Int,_ d:Int)->String?{
 let j=i+d
 guard j>=0,j<toks.count,toks[j].sentence==toks[i].sentence else{return nil}
 return toks[j].low
}
func pronDetect(_ toks:[PronToken],_ i:Int)->String?{
 guard let rules=pronRuleTable[toks[i].low] else{return nil}
 let p=pronNeighbour(toks,i,-1)
 let p2 = p==nil ? nil : pronNeighbour(toks,i,-2)
 let n=pronNeighbour(toks,i,1)
 for r in rules{
  if let s=r.start,s != (p==nil){continue}
  if let a=r.prev{guard let p,a.contains(p) else{continue}}
  if let a=r.prev2{guard let p2,a.contains(p2) else{continue}}
  if let a=r.next{guard let n,a.contains(n) else{continue}}
  if let a=r.near{
   var hit=false
   var j=max(0,i-6)
   while j<=min(toks.count-1,i+6){
    if j != i,toks[j].sentence==toks[i].sentence,a.contains(toks[j].low){hit=true;break}
    j+=1
   }
   if !hit{continue}
  }
  return r.s
 }
 return nil
}
func pronKey(_ toks:[PronToken],_ i:Int)->String{
 var before=[String](),after=[String]()
 var d=1
 while d<=3,let w=pronNeighbour(toks,i,-d){before.insert(w,at:0);d+=1}
 d=1
 while d<=3,let w=pronNeighbour(toks,i,d){after.append(w);d+=1}
 return before.joined(separator:" ")+"|"+after.joined(separator:" ")
}
func pronCase(_ original:String,_ spoken:String)->String{
 guard !spoken.isEmpty else{return spoken}
 if original.count>1,original==original.uppercased(),original != original.lowercased(){return spoken.uppercased()}
 if let f=original.first,f.isUppercase{return spoken.prefix(1).uppercased()+spoken.dropFirst()}
 return spoken
}

struct PronOccurrence:Identifiable{
 var range:NSRange
 var original:String
 var word:String
 var detected:String?
 var applied:String?
 var spoken:String
 var note:String
 var key:String
 var snippet:String
 var overridden:Bool
 var unsure:Bool
 var id:Int{range.location}
}
struct PronHit{
 var range:NSRange
 var spoken:String
}
struct PronAnalysis{
 var occurrences=[PronOccurrence]()
 var hits=[PronHit]()
}

func pronDictionaryHits(_ text:String,_ book:PronunciationBook)->[PronHit]{
 let ns=text as NSString
 var found=[PronHit]()
 for e in book.entries where e.enabled{
  let word=e.word.trimmingCharacters(in:.whitespacesAndNewlines)
  let spoken=e.spoken.trimmingCharacters(in:.whitespacesAndNewlines)
  if word.isEmpty||spoken.isEmpty{continue}
  let parts=word.split(whereSeparator:{$0.isWhitespace}).map{NSRegularExpression.escapedPattern(for:String($0))}
  let pattern="(?<![\\p{L}\\p{N}])"+parts.joined(separator:"\\s+")+"(?![\\p{L}\\p{N}])"
  guard let re=try? NSRegularExpression(pattern:pattern,options:e.matchCase ? []:[.caseInsensitive]) else{continue}
  for m in re.matches(in:text,range:NSRange(location:0,length:ns.length)){found.append(PronHit(range:m.range,spoken:spoken))}
 }
 found.sort{$0.range.location != $1.range.location ? $0.range.location<$1.range.location : $0.range.length>$1.range.length}
 var kept=[PronHit](),end=0
 for h in found where h.range.location>=end{kept.append(h);end=h.range.location+h.range.length}
 return kept
}

func pronResolve(_ s:HeteronymSetting,_ detected:String?,_ ov:SenseChoice?)->(sense:String?,note:String){
 func label(_ x:String)->String{x=="A" ? s.aLabel:s.bLabel}
 if let ov{
  switch ov{
  case .a:return ("A","Your choice here: "+label("A"))
  case .b:return ("B","Your choice here: "+label("B"))
  case .leave:return (nil,"Your choice here: leave as written")
  }
 }
 switch s.mode{
 case .off:return (nil,"This word is switched off in Tricky Words")
 case .alwaysA:return ("A","Setting: always "+label("A"))
 case .alwaysB:return ("B","Setting: always "+label("B"))
 case .auto:
  if let d=detected{return (d,"Automatic: "+label(d))}
  return (nil,"Not sure. Left as written")
 case .autoA:
  if let d=detected{return (d,"Automatic: "+label(d))}
  return ("A","Not sure. Using A: "+label("A"))
 case .autoB:
  if let d=detected{return (d,"Automatic: "+label(d))}
  return ("B","Not sure. Using B: "+label("B"))
 }
}

func pronAnalyze(_ text:String,_ book:PronunciationBook)->PronAnalysis{
 var result=PronAnalysis()
 guard book.enabled else{return result}
 let ns=text as NSString
 result.hits=pronDictionaryHits(text,book)
 let toks=pronTokens(text)
 var settings=[String:HeteronymSetting]()
 for h in book.heteronyms{settings[h.word.lowercased()]=h}
 for i in 0..<toks.count{
  guard let s=settings[toks[i].low],pronRuleTable[toks[i].low] != nil else{continue}
  let r=toks[i].range
  if result.hits.contains(where:{NSIntersectionRange($0.range,r).length>0}){continue}
  let key=pronKey(toks,i)
  let ov=book.overrides.first{$0.word==toks[i].low && $0.context==key}?.choice
  let detected=pronDetect(toks,i)
  let res=pronResolve(s,detected,ov)
  let original=ns.substring(with:r)
  var spoken=""
  if let sense=res.sense{spoken=pronCase(original,sense=="A" ? s.aSpoken:s.bSpoken)}
  let lo=max(0,r.location-45),hi=min(ns.length,r.location+r.length+45)
  let before=ns.substring(with:NSRange(location:lo,length:r.location-lo))
  let after=ns.substring(with:NSRange(location:r.location+r.length,length:hi-r.location-r.length))
  var snippet=before+"["+original+"]"+after
  if lo>0{snippet="…"+snippet}
  if hi<ns.length{snippet+="…"}
  snippet=snippet.replacingOccurrences(of:"\n",with:" ")
  result.occurrences.append(PronOccurrence(range:r,original:original,word:toks[i].low,detected:detected,applied:res.sense,spoken:spoken,note:res.note,key:key,snippet:snippet,overridden:ov != nil,unsure:detected==nil && ov==nil))
 }
 return result
}

func applyPronunciation(_ text:String,_ book:PronunciationBook)->String{
 guard book.enabled else{return text}
 let a=pronAnalyze(text,book)
 var changes=a.hits.map{($0.range,$0.spoken)}
 for o in a.occurrences where !o.spoken.isEmpty{changes.append((o.range,o.spoken))}
 if changes.isEmpty{return text}
 changes.sort{$0.0.location>$1.0.location}
 let out=NSMutableString(string:text)
 for c in changes{out.replaceCharacters(in:c.0,with:c.1)}
 return out as String
}

// MARK: Pronunciation end

// Pronunciation storage (outside the tested block because it needs the data folder)
let pronunciationURL = root.appendingPathComponent("pronunciation.json")
func savePronunciation(_ b:PronunciationBook){
 let e=JSONEncoder();e.outputFormatting=[.prettyPrinted,.sortedKeys]
 try? FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
 if let d=try? e.encode(b){try? d.write(to:pronunciationURL,options:.atomic)}
}
func loadPronunciation()->PronunciationBook{
 guard let d=try? Data(contentsOf:pronunciationURL) else{return PronunciationBook()}
 if let b=try? JSONDecoder().decode(PronunciationBook.self,from:d){return pronMigrate(b)}
 try? d.write(to:root.appendingPathComponent("pronunciation.unreadable.json"),options:.atomic)
 return PronunciationBook()
}

// MARK: Pauses begin
// Extra pause settings, in this order: scene break, chapter (before the heading), chapter title (after the heading).
let pauseExtraDefaults=[1200.0,2000.0,1000.0]
let pauseExtraControls:[(String,Double,Double,Double)]=[("Scene break",0,6000,50),("Chapter (before heading)",0,8000,50),("Chapter title (after heading)",0,8000,50)]
// Settings saved before the Chapter title pause existed have two values: they are kept and the new one gets its default.
// Anything unreadable or out of range falls back to the defaults.
func pauseExtraClean(_ saved:[Double]?)->[Double]{
 guard var a=saved,a.count==2 || a.count==3 else{return pauseExtraDefaults}
 if a.count==2{a.append(pauseExtraDefaults[2])}
 guard a.indices.allSatisfy({a[$0]>=pauseExtraControls[$0].1 && a[$0]<=pauseExtraControls[$0].2}) else{return pauseExtraDefaults}
 return a
}
// Chapter and scene-break pauses. A "break" is a point in the manuscript where the engine inserts silence
// between two separate audio clips. Breaks never change the manuscript text.
struct PauseBreak:Equatable{
 var offset:Int   // UTF-16 offset in the text the breaks were computed for
 var skip:Int     // characters at that offset that are not spoken (a scene-break symbol line), otherwise 0
 var kind:String  // "scene", "chapter" (before a heading) or "title" (after a heading)
 var ms:Int
}
enum PausePiece:Equatable{
 case text(String)
 case gap(String,Int)
 var isGap:Bool{if case .gap=self{return true};return false}
}

// Symbol-only lines such as "***" or "[scene break]" become scene breaks and are not spoken.
// Scene offsets recorded by the Word importer and chapter offsets (for chapters the user kept) are added.
// With titleMs set, every chapter also gets a "title" break at the end of its heading line, so the heading is
// not run into the first sentence of the chapter.
func pauseBreaks(_ text:String,scenes:[Int],chapters:[Int],sceneMs:Int,chapterMs:Int,titleMs:Int?=nil)->[PauseBreak]{
 let ns=text as NSString
 var found=[PauseBreak]()
 var pos=0
 while pos<ns.length{
  let line=ns.lineRange(for:NSRange(location:pos,length:0))
  if line.length==0{break}
  if isSceneBreakText(ns.substring(with:line).trimmingCharacters(in:.whitespacesAndNewlines)){
   found.append(PauseBreak(offset:line.location,skip:line.length,kind:"scene",ms:sceneMs))
  }
  pos=NSMaxRange(line)
 }
 for o in scenes where o>=0 && o<=ns.length{found.append(PauseBreak(offset:o,skip:0,kind:"scene",ms:sceneMs))}
 for o in chapters where o>=0 && o<=ns.length{
  found.append(PauseBreak(offset:o,skip:0,kind:"chapter",ms:chapterMs))
  if let titleMs,o<ns.length{
   let end=NSMaxRange(ns.lineRange(for:NSRange(location:o,length:0)))
   found.append(PauseBreak(offset:end,skip:0,kind:"title",ms:titleMs))
  }
 }
 return found.sorted{$0.offset<$1.offset}
}

// Cuts the text in `range` at the breaks. Blank text pieces are dropped, breaks with only blank text between them
// are merged and the longest one wins (pauses never add up), and, when trimEdges is true, breaks at the very start
// or end are dropped because there is no audio on one side of them.
func splitAtBreaks(_ text:String,_ breaks:[PauseBreak],in range:NSRange,trimEdges:Bool=true)->[PausePiece]{
 let ns=text as NSString
 let end=NSMaxRange(range)
 var raw=[PausePiece](),cursor=range.location,last=range.location
 // A break that falls inside text skipped by an earlier break (a symbol line) is still a pause at the same place.
 for b in breaks where b.offset>=range.location && b.offset<=end && b.offset>=last{
  if b.offset>cursor{raw.append(.text(ns.substring(with:NSRange(location:cursor,length:b.offset-cursor))))}
  raw.append(.gap(b.kind,b.ms))
  cursor=max(cursor,min(end,b.offset+b.skip))
  last=b.offset
 }
 if end>cursor{raw.append(.text(ns.substring(with:NSRange(location:cursor,length:end-cursor))))}
 var out=[PausePiece]()
 for p in raw{
  switch p{
  case .text(let t):
   if !t.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{out.append(p)}
  case .gap(let kind,let ms):
   if let last=out.last,case .gap(_,let ms0)=last{
    if ms>ms0 || (ms==ms0 && kind=="chapter"){out[out.count-1]=p}
   }else{out.append(p)}
  }
 }
 if trimEdges{
  while let f=out.first,f.isGap{out.removeFirst()}
  while let l=out.last,l.isGap{out.removeLast()}
 }
 return out
}

// For a piece of text that starts at `base` in the manuscript. Returns nil when nothing needs to change,
// so ordinary text keeps going to the engine as one plain string.
func pausePieces(_ src:String,base:Int,_ breaks:[PauseBreak])->[PausePiece]?{
 let n=(src as NSString).length
 let inside=breaks.filter{$0.offset>=base && $0.offset<=base+n}
 if inside.isEmpty{return nil}
 let shifted=inside.map{PauseBreak(offset:$0.offset-base,skip:$0.skip,kind:$0.kind,ms:$0.ms)}
 let pieces=splitAtBreaks(src,shifted,in:NSRange(location:0,length:n))
 if inside.allSatisfy({$0.skip==0}) && !pieces.contains(where:{$0.isGap}){return nil}
 return pieces
}

func pauseSpans(_ pieces:[PausePiece],voice:String,_ transform:(String)->String)->[[String:String]]{
 pieces.map{p in
  switch p{
  case .text(let t):return ["voice":voice,"text":transform(t)]
  case .gap(let kind,let ms):return ["break":kind,"ms":String(ms)]
  }
 }
}
// MARK: Pauses end

// MARK: Project begin
// The working project: one automatically saved copy of the manuscript and settings, plus a record of the audio
// saved for it. This is a production workspace, not a library: one project at a time, kept until you clear it.
struct ProjectFile:Codable,Equatable{
 var version=1
 var savedAt=Date(timeIntervalSince1970:0)
 var manuscript=""
 var voice="Default voice"
 var values=[Double]()
 var advanced=[Double]()
 var pauseExtra=[Double]()
 var castFingerprint=""   // identifies the manuscript the cast data belongs to
 var castData:Data?       // cast settings for that manuscript, exactly as the app keeps them
 var castEnabled=false
 var importName=""
 var quality:QualitySettings?   // optional finishing choices
 init(){}
 init(from decoder:Decoder)throws{
  let c=try decoder.container(keyedBy:CodingKeys.self)
  version=(try? c.decodeIfPresent(Int.self,forKey:.version)) ?? 1
  savedAt=(try? c.decodeIfPresent(Date.self,forKey:.savedAt)) ?? Date(timeIntervalSince1970:0)
  manuscript=(try? c.decodeIfPresent(String.self,forKey:.manuscript)) ?? ""
  voice=(try? c.decodeIfPresent(String.self,forKey:.voice)) ?? "Default voice"
  values=(try? c.decodeIfPresent([Double].self,forKey:.values)) ?? []
  advanced=(try? c.decodeIfPresent([Double].self,forKey:.advanced)) ?? []
  pauseExtra=(try? c.decodeIfPresent([Double].self,forKey:.pauseExtra)) ?? []
  castFingerprint=(try? c.decodeIfPresent(String.self,forKey:.castFingerprint)) ?? ""
  castData=try? c.decodeIfPresent(Data.self,forKey:.castData)
  castEnabled=(try? c.decodeIfPresent(Bool.self,forKey:.castEnabled)) ?? false
  importName=(try? c.decodeIfPresent(String.self,forKey:.importName)) ?? ""
  quality=try? c.decodeIfPresent(QualitySettings.self,forKey:.quality)
 }
 // Same content, ignoring when it was saved.
 func sameContent(_ o:ProjectFile)->Bool{
  var a=self;a.savedAt=o.savedAt
  return a==o
 }
}

struct ProjectPaths{
 let base:URL,file:URL,backup:URL,audio:URL,passages:URL,run:URL,manifest:URL,lastTake:URL,lastTakeInfo:URL,quality:URL
 init(root:URL){
  let b=root.appendingPathComponent("Project",isDirectory:true)
  let a=b.appendingPathComponent("audio",isDirectory:true)
  base=b
  file=b.appendingPathComponent("project.json")
  backup=b.appendingPathComponent("project.backup.json")
  audio=a
  passages=a.appendingPathComponent("passages",isDirectory:true)
  run=a.appendingPathComponent("run.json")
  manifest=a.appendingPathComponent("manifest.json")
  lastTake=a.appendingPathComponent("last-take.wav")
  lastTakeInfo=a.appendingPathComponent("last-take.json")
  quality=a.appendingPathComponent("quality.json")
 }
}

func makeProjectEncoder()->JSONEncoder{let e=JSONEncoder();e.dateEncodingStrategy = .iso8601;e.outputFormatting=[.sortedKeys];return e}
func makeProjectDecoder()->JSONDecoder{let d=JSONDecoder();d.dateDecodingStrategy = .iso8601;return d}

func projectRead(_ url:URL)->ProjectFile?{
 guard let data=try? Data(contentsOf:url),let p=try? makeProjectDecoder().decode(ProjectFile.self,from:data) else{return nil}
 return p
}

// The previous copy is kept as a backup when the manuscript has changed, but at most about once a minute,
// so the backup is a recent earlier version rather than a copy of the last keystroke. An empty earlier copy
// is never kept: after you clear the manuscript, the backup still holds the last text that existed.
func shouldKeepBackup(existing:ProjectFile?,new:ProjectFile,backupAge:TimeInterval?)->Bool{
 guard let existing,!existing.manuscript.isEmpty,existing.manuscript != new.manuscript else{return false}
 guard let age=backupAge else{return true}
 return age>60
}

@discardableResult
func projectWrite(_ p:ProjectFile,_ paths:ProjectPaths,now:Date=Date())->Bool{
 let files=FileManager.default
 do{
  try files.createDirectory(at:paths.base,withIntermediateDirectories:true)
  let existing=projectRead(paths.file)
  if let existing,existing.sameContent(p){return true}
  var age:TimeInterval?=nil
  if let attrs=try? files.attributesOfItem(atPath:paths.backup.path),let m=attrs[.modificationDate] as? Date{age=now.timeIntervalSince(m)}
  if shouldKeepBackup(existing:existing,new:p,backupAge:age),let old=try? Data(contentsOf:paths.file){
   try old.write(to:paths.backup,options:.atomic)
  }
  try makeProjectEncoder().encode(p).write(to:paths.file,options:.atomic)
  return true
 }catch{return false}
}

enum Recovery:Equatable{case none,restore,offer}
// At launch: nothing to do when the saved project matches what is on screen, restore it when the manuscript is
// empty (settings were lost), and otherwise ask, so that neither copy is ever overwritten without a choice.
func recoveryDecision(current:String,saved:ProjectFile?)->Recovery{
 guard let saved,!saved.manuscript.isEmpty else{return .none}
 if current==saved.manuscript{return .none}
 return current.isEmpty ? .restore : .offer
}

// What the engine reports about saved audio (plan.json and run.json). Every field is optional on the way in.
struct RunRecord:Codable,Equatable{
 var state:String?
 var total:Int?
 var done:Int?
 var reused:Int?
 var rendered:Int?
 var startedAt:String?
 var finishedAt:String?
 var assemblyHash:String?
}
struct AudioPlanEntry:Codable,Equatable{
 var index=0
 var key=""
 var state=""
}
struct AudioPlan:Codable,Equatable{
 var total=0,ready=0,outdated=0,missing=0
 var unusedFiles=0,unusedBytes=0,storeBytes=0,removedFiles=0,removedBytes=0
 var assemblyHash=""
 var lastRun:RunRecord?
 var passages=[AudioPlanEntry]()
 init(){}
 init(from decoder:Decoder)throws{
  let c=try decoder.container(keyedBy:CodingKeys.self)
  total=(try? c.decodeIfPresent(Int.self,forKey:.total)) ?? 0
  ready=(try? c.decodeIfPresent(Int.self,forKey:.ready)) ?? 0
  outdated=(try? c.decodeIfPresent(Int.self,forKey:.outdated)) ?? 0
  missing=(try? c.decodeIfPresent(Int.self,forKey:.missing)) ?? 0
  unusedFiles=(try? c.decodeIfPresent(Int.self,forKey:.unusedFiles)) ?? 0
  unusedBytes=(try? c.decodeIfPresent(Int.self,forKey:.unusedBytes)) ?? 0
  storeBytes=(try? c.decodeIfPresent(Int.self,forKey:.storeBytes)) ?? 0
  removedFiles=(try? c.decodeIfPresent(Int.self,forKey:.removedFiles)) ?? 0
  removedBytes=(try? c.decodeIfPresent(Int.self,forKey:.removedBytes)) ?? 0
  assemblyHash=(try? c.decodeIfPresent(String.self,forKey:.assemblyHash)) ?? ""
  lastRun=try? c.decodeIfPresent(RunRecord.self,forKey:.lastRun)
  passages=(try? c.decodeIfPresent([AudioPlanEntry].self,forKey:.passages)) ?? []
 }
}

func readRunRecord(_ url:URL)->RunRecord?{
 guard let data=try? Data(contentsOf:url),let r=try? JSONDecoder().decode(RunRecord.self,from:data),r.state != nil else{return nil}
 return r
}

func audioSummary(_ p:AudioPlan?)->String{
 guard let p else{return "Audio has not been checked yet."}
 if p.total==0{return "Nothing to narrate yet."}
 if p.ready==p.total{return "All \(p.total) passages have saved audio."}
 if p.ready==0 && p.outdated==0{return "No audio is saved for this text yet · \(p.total) passages."}
 var parts=["\(p.ready) of \(p.total) passages ready"]
 if p.outdated>0{parts.append("\(p.outdated) outdated")}
 if p.missing>0{parts.append("\(p.missing) missing")}
 return parts.joined(separator:" · ")
}

// A line about the last generation, or nil when there is nothing worth saying.
func runStatus(_ r:RunRecord?)->String?{
 guard let r,let state=r.state else{return nil}
 let done=r.done ?? 0,total=r.total ?? 0
 let kept=" Those passages are saved; Generate continues from there."
 switch state{
 case "running":return "A generation did not finish. The app or the Mac stopped unexpectedly after \(done) of \(total) passages."+kept
 case "stopped":return "Stopped after \(done) of \(total) passages."+kept
 case "failed":return "A generation failed after \(done) of \(total) passages."+kept
 case "complete":return "Last generation finished: \(total) passages"+((r.reused ?? 0)>0 ? ", \(r.reused ?? 0) reused.":".")
 default:return nil
 }
}

struct LastTakeInfo:Codable,Equatable{
 var savedAt=Date(timeIntervalSince1970:0)
 var bytes=0
 var textKey=""
 var assemblyHash:String?
 var kind="narration"
}
enum TakeFreshness:Equatable{case none,current,outdated,unknown}
// Whether the saved take still matches the manuscript and, once the audio has been checked, the exact audio.
func takeFreshness(_ info:LastTakeInfo?,textKey:String,plan:AudioPlan?)->TakeFreshness{
 guard let info else{return .none}
 if info.textKey != textKey{return .outdated}
 guard let plan,!plan.assemblyHash.isEmpty,let h=info.assemblyHash else{return .unknown}
 return plan.assemblyHash==h ? .current : .outdated
}
func takeFreshnessText(_ f:TakeFreshness)->String{
 switch f{
 case .none:return "No take has been saved yet."
 case .current:return "Matches the current text and settings."
 case .outdated:return "The text or settings have changed since this take was made."
 case .unknown:return "Same text as when it was made. Check Audio to compare the settings."
 }
}
func humanBytes(_ n:Int)->String{ByteCountFormatter.string(fromByteCount:Int64(n),countStyle:.file)}
func countWords(_ s:String)->Int{s.split(whereSeparator:{$0.isWhitespace}).count}
// Optional finishing of the assembled take. Everything is off unless asked for, and none of it changes the saved passages.
struct QualitySettings:Codable,Equatable{
 var loudnessOn=false
 var targetDb = -20.0
 var ceilingDb = -3.0
 var trimOn=false
 var detectOn=false
 init(){}
 init(from decoder:Decoder)throws{
  let c=try decoder.container(keyedBy:CodingKeys.self)
  loudnessOn=(try? c.decodeIfPresent(Bool.self,forKey:.loudnessOn)) ?? false
  targetDb=(try? c.decodeIfPresent(Double.self,forKey:.targetDb)) ?? -20
  ceilingDb=(try? c.decodeIfPresent(Double.self,forKey:.ceilingDb)) ?? -3
  trimOn=(try? c.decodeIfPresent(Bool.self,forKey:.trimOn)) ?? false
  detectOn=(try? c.decodeIfPresent(Bool.self,forKey:.detectOn)) ?? false
 }
 var isOn:Bool{loudnessOn || trimOn || detectOn}
 // The ranges the sliders offer; anything else (a damaged file) is pulled back into them.
 func clamped()->QualitySettings{
  var q=self
  q.targetDb=q.targetDb.isFinite ? min(-14,max(-26,q.targetDb.rounded())) : -20
  q.ceilingDb=q.ceilingDb.isFinite ? min(-1,max(-9,q.ceilingDb.rounded())) : -3
  return q
 }
 // What the engine is told (STUDIO_QUALITY), or nil when nothing is switched on.
 func environmentValue()->String?{
  guard isOn else{return nil}
  let q=clamped()
  var d=[String:Any]()
  if q.loudnessOn{d["loudness"]=q.targetDb;d["ceiling"]=q.ceilingDb}
  if q.trimOn{d["trim"]=true}
  if q.detectOn{d["detect"]=true}
  guard let data=try? JSONSerialization.data(withJSONObject:d,options:[.sortedKeys]) else{return nil}
  return String(decoding:data,as:UTF8.self)
 }
}
let qualityDefaultsKey="qualityV1"
func qualityLoad(_ d:UserDefaults=UserDefaults.standard)->QualitySettings{
 guard let data=d.data(forKey:qualityDefaultsKey),let q=try? JSONDecoder().decode(QualitySettings.self,from:data) else{return QualitySettings()}
 return q.clamped()
}
func qualitySave(_ q:QualitySettings,_ d:UserDefaults=UserDefaults.standard){
 if let data=try? JSONEncoder().encode(q){d.set(data,forKey:qualityDefaultsKey)}
}

// What the engine reports after finishing a take (quality.json). Every field is optional on the way in.
struct QualityPassage:Codable,Equatable{
 var index=0
 var seconds=0.0
 var flags=[String]()
 init(){}
 init(from decoder:Decoder)throws{
  let c=try decoder.container(keyedBy:CodingKeys.self)
  index=(try? c.decodeIfPresent(Int.self,forKey:.index)) ?? 0
  seconds=(try? c.decodeIfPresent(Double.self,forKey:.seconds)) ?? 0
  flags=(try? c.decodeIfPresent([String].self,forKey:.flags)) ?? []
 }
}
struct QualityReport:Codable,Equatable{
 var finishedAt:String?
 var loudnessApplied=false
 var trimApplied=false
 var detectApplied=false
 var targetDb:Double?
 var ceilingDb:Double?
 var measuredDb:Double?
 var finalDb:Double?
 var gainDb:Double?
 var gainLimited=false
 var peakBeforeDb:Double?
 var peakAfterDb:Double?
 var limitedBlocks=0
 var clamped=0
 var trimmedMs=0
 var checked=0
 var flagged=[QualityPassage]()
 init(){}
 init(from decoder:Decoder)throws{
  let c=try decoder.container(keyedBy:CodingKeys.self)
  finishedAt=try? c.decodeIfPresent(String.self,forKey:.finishedAt)
  loudnessApplied=(try? c.decodeIfPresent(Bool.self,forKey:.loudnessApplied)) ?? false
  trimApplied=(try? c.decodeIfPresent(Bool.self,forKey:.trimApplied)) ?? false
  detectApplied=(try? c.decodeIfPresent(Bool.self,forKey:.detectApplied)) ?? false
  targetDb=try? c.decodeIfPresent(Double.self,forKey:.targetDb)
  ceilingDb=try? c.decodeIfPresent(Double.self,forKey:.ceilingDb)
  measuredDb=try? c.decodeIfPresent(Double.self,forKey:.measuredDb)
  finalDb=try? c.decodeIfPresent(Double.self,forKey:.finalDb)
  gainDb=try? c.decodeIfPresent(Double.self,forKey:.gainDb)
  gainLimited=(try? c.decodeIfPresent(Bool.self,forKey:.gainLimited)) ?? false
  peakBeforeDb=try? c.decodeIfPresent(Double.self,forKey:.peakBeforeDb)
  peakAfterDb=try? c.decodeIfPresent(Double.self,forKey:.peakAfterDb)
  limitedBlocks=(try? c.decodeIfPresent(Int.self,forKey:.limitedBlocks)) ?? 0
  clamped=(try? c.decodeIfPresent(Int.self,forKey:.clamped)) ?? 0
  trimmedMs=(try? c.decodeIfPresent(Int.self,forKey:.trimmedMs)) ?? 0
  checked=(try? c.decodeIfPresent(Int.self,forKey:.checked)) ?? 0
  flagged=(try? c.decodeIfPresent([QualityPassage].self,forKey:.flagged)) ?? []
 }
}
func readQualityReport(_ url:URL)->QualityReport?{
 guard let data=try? Data(contentsOf:url),let r=try? JSONDecoder().decode(QualityReport.self,from:data) else{return nil}
 return r
}
func flagWording(_ flag:String)->String{
 switch flag{
 case "clipping":return "possible clipping (distorted peaks)"
 case "silent":return "almost silent"
 case "very-quiet":return "very quiet"
 case "long-silence":return "a long silence inside"
 case "spike":return "a sudden loud burst"
 case "pace":return "an unusual speaking pace"
 case "empty":return "no audio"
 default:return flag
 }
}
func dbText(_ v:Double)->String{String(format:"%.1f dB",v)}
// Plain lines describing what finishing did to the last take.
func qualityLines(_ r:QualityReport?)->[String]{
 guard let r else{return []}
 var out=[String]()
 if r.loudnessApplied{
  if let m=r.measuredDb,let f=r.finalDb{
   let change=String(format:"%+.1f dB",r.gainDb ?? 0)
   let capped=r.gainLimited ? ", the most the app will add":""
   out.append("Loudness: \(dbText(m)) to \(dbText(f)) (\(change)\(capped))")
  }else{out.append("Loudness: no speech was found to level.")}
  if let p=r.peakAfterDb{
   var line="Highest peak: "+dbText(p)
   if r.limitedBlocks>0{line+=". The limiter held peaks down for about \(r.limitedBlocks*5) ms in total."}
   out.append(line)
  }
 }
 if r.trimApplied{out.append(String(format:"Trimmed %.1f s of long silence from the ends of passages.",Double(r.trimmedMs)/1000))}
 if r.detectApplied{
  out.append(r.flagged.isEmpty ? "Checked \(r.checked) passages: nothing unusual found." : "\(r.flagged.count) of \(r.checked) passages are worth a listen (flags can be false alarms):")
  for p in r.flagged.prefix(12){out.append("Passage \(p.index): "+p.flags.map(flagWording).joined(separator:", "))}
  if r.flagged.count>12{out.append("and \(r.flagged.count-12) more")}
 }
 return out
}
// MARK: Project end

// The environment every engine run gets. Development builds never download into, or write to, the shared model cache.
func engineEnvironment() throws->[String:String]{
 var env=ProcessInfo.processInfo.environment
 env["STUDIO_ROOT"]=root.path
 env["PYTHONDONTWRITEBYTECODE"]="1"
 env["HF_HUB_DISABLE_TELEMETRY"]="1"
 #if DEV
 // Never download into, or write to, the shared model cache from a development build.
 env["HF_HUB_OFFLINE"]="1"
 env["TRANSFORMERS_OFFLINE"]="1"
 let devTemp=root.appendingPathComponent("tmp")
 try fm.createDirectory(at:devTemp,withIntermediateDirectories:true)
 env["TMPDIR"]=devTemp.path
 #endif
 return env
}

struct QuoteMark:Equatable{
 let id:Int
 let range:NSRange
 let pending:Bool
}
final class ReviewText:NSTextView {
 var marks=[QuoteMark]()
 var ask:((Int,NSPoint)->Void)?
 var lastJump=0
 var lastReveal=0
 var marking=false
 var pins=[Int:NSButton]()
 var menuPopover:NSPopover?
 func refreshPins(){
  guard let lm=layoutManager, let tc=textContainer,window != nil else{return}
  let origin=textContainerOrigin
  let viewport=visibleRect.offsetBy(dx:-origin.x,dy:-origin.y)
  let visible=lm.characterRange(forGlyphRange:lm.glyphRange(forBoundingRect:viewport,in:tc),actualGlyphRange:nil)
  var ids=Set<Int>(),rows=Set<Int>()
  for m in marks where m.pending && NSLocationInRange(m.range.location,visible) && NSMaxRange(m.range)<=(string as NSString).length {
   let g=lm.glyphIndexForCharacter(at:m.range.location)
   let y=Int(lm.lineFragmentRect(forGlyphAt:g,effectiveRange:nil).minY+origin.y)
   guard rows.insert(y).inserted else{continue}
   ids.insert(m.id)
   let pin=pins[m.id] ?? NSButton(title:"?",target:self,action:#selector(chooseMark(_:)))
   pin.tag=m.id;pin.isBordered=false;pin.font=NSFont.boldSystemFont(ofSize:14)
   pin.wantsLayer=true;pin.layer?.cornerRadius=10;pin.layer?.backgroundColor=NSColor.controlAccentColor.cgColor
   pin.contentTintColor = .white
   pin.setAccessibilityLabel("Choose speaker for line "+String(m.id+1))
   pin.frame=NSRect(x:4,y:y,width:20,height:20)
   if pin.superview==nil {addSubview(pin)}
   pins[m.id]=pin
  }
  for id in Array(pins.keys) where !ids.contains(id){pins.removeValue(forKey:id)?.removeFromSuperview()}
 }
 @objc func chooseMark(_ sender:NSButton){ask?(sender.tag,sender.frame.origin)}
 override func viewDidMoveToWindow(){
  super.viewDidMoveToWindow()
  if let clip=enclosingScrollView?.contentView {
   clip.postsBoundsChangedNotifications=true
   NotificationCenter.default.addObserver(self,selector:#selector(scrolled(_:)),name:NSView.boundsDidChangeNotification,object:clip)
  }
  later()
 }
 @objc func scrolled(_ n:Notification){later()}
 func later(){DispatchQueue.main.async{[weak self] in self?.refreshPins()}}
 override func setFrameSize(_ size:NSSize){super.setFrameSize(size);later()}
 func decorate(_ next:[QuoteMark]){
  guard next != marks,let lm=layoutManager else{return}
  let all=NSRange(location:0,length:(string as NSString).length)
  for key in [NSAttributedString.Key.underlineStyle,.backgroundColor,.underlineColor] {lm.removeTemporaryAttribute(key,forCharacterRange:all)}
  marks=next;later()
  for m in marks where m.pending && NSMaxRange(m.range)<=all.length {
   lm.addTemporaryAttributes([.underlineStyle:NSUnderlineStyle.single.rawValue,.underlineColor:NSColor.labelColor,.backgroundColor:NSColor.systemYellow.withAlphaComponent(0.23)],forCharacterRange:m.range)
  }
  needsDisplay=true
 }
 override func mouseDown(with event:NSEvent){
  let p=convert(event.locationInWindow,from:nil)

  super.mouseDown(with:event)
  guard event.clickCount==1,selectedRange().length==0,!event.modifierFlags.contains(.shift) else{return}
  let index=characterIndexForInsertion(at:p)
  if let m=marks.first(where:{$0.pending && NSLocationInRange(index,$0.range)}) {ask?(m.id,p)}
 }
}
struct ManuscriptView:NSViewRepresentable {
 @Binding var text:String
 @Binding var excerpt:String
 @Binding var current:Int?
 let marks:[QuoteMark]
 let jump:Int
 let reveal:RevealRequest
 let menu:(Int,NSPopover)->AnyView
 class Coordinator:NSObject,NSTextViewDelegate{
  var parent:ManuscriptView
  init(_ p:ManuscriptView){parent=p}
  func textDidChange(_ note:Notification){
   guard let t=note.object as? ReviewText,!t.marking else{return}
   t.decorate([]);parent.text=t.string;parent.current=nil;parent.excerpt=""
  }
  func textViewDidChangeSelection(_ note:Notification){
   guard let t=note.object as? ReviewText,!t.marking else{return}
   let n=t.string as NSString
   let rs=t.selectedRanges.map{$0.rangeValue}.filter{NSMaxRange($0)<=n.length}
   parent.excerpt=rs.map{n.substring(with:$0)}.joined(separator:"\n").trimmingCharacters(in:.whitespacesAndNewlines)
   let pos=t.selectedRange().location
   parent.current=t.marks.first{NSLocationInRange(pos,$0.range)}?.id
  }
 }
 func makeCoordinator()->Coordinator {Coordinator(self)}
 func makeNSView(context:Context)->NSScrollView{
  let scroll=NSScrollView()
  scroll.hasVerticalScroller=true;scroll.drawsBackground=true
  let storage=NSTextStorage(),lm=NSLayoutManager()
  let tc=NSTextContainer(containerSize:NSSize(width:400,height:CGFloat.greatestFiniteMagnitude))
  tc.widthTracksTextView=true;storage.addLayoutManager(lm);lm.addTextContainer(tc)
  let t=ReviewText(frame:NSRect(x:0,y:0,width:400,height:200),textContainer:tc)
  t.minSize=NSSize(width:0,height:0);t.maxSize=NSSize(width:CGFloat.greatestFiniteMagnitude,height:CGFloat.greatestFiniteMagnitude)
  t.isVerticallyResizable=true;t.isHorizontallyResizable=false;t.autoresizingMask=[.width]
  t.isRichText=false;t.allowsUndo=true;t.isAutomaticQuoteSubstitutionEnabled=false
  t.textContainerInset=NSSize(width:24,height:12);t.font=NSFont.systemFont(ofSize:17)
  let style=NSMutableParagraphStyle();style.lineSpacing=5;t.defaultParagraphStyle=style
  t.setAccessibilityLabel("Manuscript");scroll.documentView=t;t.delegate=context.coordinator
  return scroll
 }
 func updateNSView(_ scroll:NSScrollView,context:Context){
  guard let t=scroll.documentView as? ReviewText else{return}
  context.coordinator.parent=self
  t.marking=true
  defer{t.marking=false}
  if t.string != text {
   t.decorate([]);t.string=text;t.undoManager?.removeAllActions(withTarget:t)
   t.setSelectedRange(NSRange(location:0,length:0));t.scrollToBeginningOfDocument(nil)
  }
  t.decorate(marks)
  t.ask={ [weak t,weak c=context.coordinator] id,p in
   guard let t,let c else{return}
   c.parent.current=id
   t.menuPopover?.close()
   let pop=NSPopover()
   pop.behavior = .transient
   pop.animates=false
   pop.contentViewController=NSHostingController(rootView:c.parent.menu(id,pop))
   t.menuPopover=pop
   pop.show(relativeTo:NSRect(origin:p,size:NSSize(width:2,height:18)),of:t,preferredEdge:.maxY)
  }
  if reveal.token != t.lastReveal {
   t.lastReveal=reveal.token
   let length=(t.string as NSString).length
   if reveal.range.location<=length {
    let r=NSRange(location:reveal.range.location,length:min(reveal.range.length,length-reveal.range.location))
    t.setSelectedRange(r)
    t.scrollRangeToVisible(r)
    t.centerSelectionInVisibleArea(nil)
   }
  }
  if jump != t.lastJump {
   t.lastJump=jump
   guard let m=marks.first(where:{$0.id==current}) else{return}
   t.setSelectedRange(m.range)
   DispatchQueue.main.async{[weak t] in
    guard let t,t.marks.contains(m),t.lastJump==jump else{return}
    context.coordinator.parent.current=m.id
    context.coordinator.parent.excerpt=(t.string as NSString).substring(with:m.range)
    t.scrollRangeToVisible(m.range)
    t.centerSelectionInVisibleArea(nil)
   }
  }
 }
}
class Delegate:NSObject, NSApplicationDelegate {
 func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
 func applicationDidFinishLaunching(_ n:Notification){NSApp.activate(ignoringOtherApps:true)}
}
@main struct Studio:App {
 init() {
  #if SHARE
  DataMigration.upgradeInstalledApp()
  #endif
 }
 @NSApplicationDelegateAdaptor(Delegate.self) var delegate
 var body: some Scene {Window("Chatter Studio",id:"studio"){Panel()}.defaultSize(width:1050,height:735)
 .commands {
   CommandGroup(replacing:.appInfo) {
     Button("About Chatter Studio") { openWindow(id:"about") }
    }
   CommandGroup(replacing:.help) {
    Button("Chatter Studio Help") { openWindow(id:"help") }
   }
 }
 Window("About Chatter Studio",id:"about"){StudioCredits()}.windowResizability(.contentSize).restorationBehavior(.disabled)
 Window("Chatter Studio Help",id:"help"){StudioHelp()}.defaultSize(width:560,height:620).restorationBehavior(.disabled)
 }
 @Environment(\.openWindow) private var openWindow
}
struct StudioHelp:View {
 var body:some View {
  ScrollView {
   VStack(alignment:.leading,spacing:14) {
    Text("Chatter Studio Help").font(.largeTitle.bold())
    Text("A quick guide to importing a manuscript, assigning voices, and creating narration locally.").foregroundStyle(.secondary)
    Group {
     Text("1. Start with a manuscript").font(.title2.bold())
     Text("Paste text into the manuscript editor or import a Word document. Review the text before generating audio.")
     Text("2. Choose a narrator").font(.title2.bold())
     Text("Use the built-in Default voice or add a WAV recording from Add Voice. Rename voices, move unwanted recordings to Trash, and keep only voices you have permission to use.")
     Text("3. Explore voices").font(.title2.bold())
     Text("Voice Explorer can preview local WAV files or cleaned enhanced samples from Kyutai’s voice-donations collection. Preview sample is temporary and replaces the previous preview. Click Add to Selected, then Import Selected to Voice Library to keep a sample.")
     Text("4. Cast the dialogue").font(.title2.bold())
     Text("Open Cast to review likely speakers. Needs Review marks lines that need a decision. Choose a character’s voice, or choose a voice for that line only. Use Preview Conversation before generating the full cast.")
     Text("5. Generate and save").font(.title2.bold())
     Text("Generate Narration uses one narrator. Generate Cast uses the speaker assignments. When audio is ready, choose a filename and save the recording.")
     Text("Troubleshooting").font(.title2.bold())
     Text("If a control or library change does not appear, quit Chatter Studio completely and reopen it from the Desktop icon. The first launch may download Chatterbox and its speech model.")
     Text("Privacy and permissions").font(.title2.bold())
     Text("Speech generation runs locally after setup. Do not clone or distribute a person’s voice without permission. The source repository does not include personal recordings, manuscripts, settings, or generated audio.")
     Link("Open the Chatter Studio GitHub repository",destination:URL(string:"https://github.com/WallestNepten/Chatter-Studio")!)
     Link("Open Kyutai voice donations",destination:URL(string:"https://huggingface.co/kyutai/tts-voices/tree/main/voice-donations")!)
     Link("Read Kyutai license information",destination:URL(string:"https://huggingface.co/kyutai/tts-voices")!)
    }
    .fixedSize(horizontal:false,vertical:true)
   }.padding(24)
  }
 }
}
struct StudioCredits:View {
 @LocalState private var secret=false
 var body:some View {
  VStack(spacing:12) {
   Button { secret.toggle() } label:{
    Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:86,height:86)
   }.buttonStyle(.plain).accessibilityLabel("Reveal the studio supervisor")
   Text("Chatter Studio").font(.largeTitle.bold())
   Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (Build \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))").foregroundStyle(.secondary)
   Text("HI-Slop Software · Wallest Nepten").font(.headline)
   Text("Turn your manuscript into an audiobook. Choose a narrator, cast your characters, and preview their dialogue. Speech is generated locally on your Mac.").fixedSize(horizontal:false,vertical:true)
   Divider()
   Text("Built with help from OpenAI Codex.\nPowered by Resemble AI’s Chatterbox and MLX Audio.").font(.callout)
   Text("Please use voices you have permission to use.").foregroundStyle(.secondary)
   Text("🐾 Supervised by Vinny, Head of Supervision").italic().opacity(secret ? 1 : 0).accessibilityHidden(!secret)
  }.multilineTextAlignment(.center).frame(width:365).padding(26)
 }
}
struct PerformancePanel:View {
 let metrics:PerformanceSnapshot
 let appCPU:String
 let appMemory:String
 let pressure:String
 var body:some View {
  VStack(alignment:.leading,spacing:7) {
   HStack {Text("Performance").font(.headline);Spacer();Text(metrics.stage).foregroundStyle(.secondary)}
   Grid(alignment:.leading,verticalSpacing:4) {
    GridRow {Text("Backend");Text(metrics.backend+" · "+metrics.device).foregroundStyle(.secondary)}
    GridRow {Text("App CPU");Text(appCPU).monospacedDigit().foregroundStyle(.secondary)}
    GridRow {Text("App memory");Text(appMemory).monospacedDigit().foregroundStyle(.secondary)}
    GridRow {Text("System pressure");Text(pressure).foregroundStyle(.secondary)}
    GridRow {Text("Engine memory");Text(metrics.rssBytes > 0 ? ByteCountFormatter.string(fromByteCount:Int64(metrics.rssBytes),countStyle:.memory) : "—").monospacedDigit().foregroundStyle(.secondary)}
    GridRow {Text("Audio / generation");Text(metrics.audioDuration > 0 ? String(format:"%.1f s / %.1f s",metrics.audioDuration,metrics.segmentElapsed) : "—").monospacedDigit().foregroundStyle(.secondary)}
    GridRow {Text("Generation speed");Text(metrics.speed > 0 ? String(format:"%.2fx audio duration",metrics.speed) : "—").monospacedDigit().foregroundStyle(.secondary)}
   }
   Text("GPU utilization is not reported because macOS does not provide a stable public per-process value here.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
  }.padding(10).background(.quaternary.opacity(0.35),in:RoundedRectangle(cornerRadius:8))
 }
}
struct Panel:View {
 @AppStorage("manuscript") var text = ""
 @LocalState var names = library()
 @AppStorage("narrator") var voice = initialVoice
 @LocalState var values = lastSettings()
 @LocalState var advanced=advancedValues("advancedValues")
 @LocalState var pauseExtra=pauseExtraValues("pauseExtra")
 @LocalState var quality=qualityLoad()
 @LocalState var qualityReport:QualityReport?
 @AppStorage("advancedExpanded") var expanded=false
 @LocalState var status = "Ready"
 @LocalState var busy = false
 @LocalState var performanceOpen = false
 @LocalState var performance = PerformanceSnapshot()
 @LocalState var appCPU = "—"
 @LocalState var appMemory = "—"
 @LocalState var memoryPressure = "—"
 @LocalState var audio:AVAudioPlayer?
 @LocalState var take:Data?
 @LocalState var recording:AVAudioRecorder?
 @LocalState var ref:URL?
 @LocalState var name = ""
 @LocalState var preset = ""
 @LocalState var choices = (try? presets().keys.sorted()) ?? []
 @LocalState var filename = ""
 @LocalState var showLibrary = false
 @LocalState var showExplorer = false
 @LocalState var explorerItems:[ExplorerItem] = []
 @LocalState var explorerPlayer:AVAudioPlayer?
 @LocalState var explorerPreview:ExplorerItem?
 @LocalState var explorerTestText=""
 @LocalState var explorerStatus=""
 @LocalState var remoteVoices:[RemoteVoice]=[]
 @LocalState var remoteLoading=false
 @LocalState var remoteSearch=""
 @LocalState var message = ""
 @LocalState var playing = false
 @LocalState var position = 0.0
 @LocalState var micFile:URL?
 func clearMic(){if let u=micFile {try? fm.removeItem(at:u);micFile=nil}}
 func refreshPerformance(){
  let sample=shellMetric(["-p",String(getpid()),"-o","%cpu=,rss="])
  let fields=sample.split(whereSeparator:{$0==" " || $0=="\t"})
  if fields.count >= 2 {appCPU=String(fields[0])+"%";appMemory=ByteCountFormatter.string(fromByteCount:(Int64(fields[1]) ?? 0)*1024,countStyle:.memory)}
  let pressure=memoryPressureMetric()
  if !pressure.isEmpty {memoryPressure=pressure.split(separator:"\n").last.map(String.init) ?? pressure}
  if let dir=job,let data=try? Data(contentsOf:dir.appendingPathComponent("performance.json")),let value=try? JSONDecoder().decode(PerformanceSnapshot.self,from:data){performance=value}
 }
 let timer = Timer.publish(every:0.2,on:.main,in:.common).autoconnect()
 let performanceTimer = Timer.publish(every:1.0,on:.main,in:.common).autoconnect()
 @LocalState var priorText:String?
 @LocalState var chapterData:Data?
 @LocalState var isSample=false
 @LocalState var selectedPassage=""
 @LocalState var activeQuote:Int?
 @LocalState var jump=0
 @LocalState var chapters=[ChapterMark]()
 @LocalState var chapterKey=""
 @LocalState var chaptersStale=false
 @LocalState var showChapters=false
 @LocalState var importName=""
 @LocalState var importBlocks=[DocBlock]()
 @LocalState var importScenes=[Int]()
 @LocalState var priorImport:ImportRecord?
 @LocalState var reveal=RevealRequest(token:0,range:NSRange(location:0,length:0))
 @LocalState var pronBook=PronunciationBook()
 @LocalState var showPron=false
 @LocalState var pronTab=0
 @LocalState var pronOnlyReview=true
 @LocalState var pronFound=[PronOccurrence]()
 @LocalState var pronSample="She will read the book tomorrow. Yesterday I read it twice. Close the door, then wind the clock."
 @LocalState var showProject=false
 @LocalState var projectReady=false
 @LocalState var projectSaved:Date?
 @LocalState var recoveryOffer:ProjectFile?
 @LocalState var audioPlan:AudioPlan?
 @LocalState var planBusy=false
 @LocalState var runInfo:RunRecord?
 @LocalState var lastTake:LastTakeInfo?
 @LocalState var autosave:DispatchWorkItem?
 @LocalState var fullRun=false
 var markers:[QuoteMark]{dialogue.map{QuoteMark(id:$0.id,range:$0.span,pending:cast.role($0).isEmpty)}}
 func goToQuote(_ id:Int){
  guard dialogue.indices.contains(id) else{return}
  activeQuote=id;selectedPassage=dialogue[id].quote;jump+=1
 }
 func chooseSpeaker(_ id:Int,_ role:String,_ specific:String?=nil){
  guard dialogue.indices.contains(id),!busy else{return}
  var update=cast
  update.overrides[id]=role
  var map=update.lineVoices ?? [:]
  map[id]=specific;update.lineVoices=map
  cast=update;castEnabled=true;activeQuote=id
  status="Line \(id+1) · "+(specific.map(labelFor) ?? (role.isEmpty ? "Needs Review":role))
 }
 func speakerMenu(_ id:Int,_ pop:NSPopover)->AnyView{
  guard dialogue.indices.contains(id),!busy else{return AnyView(Text("Finish generating before editing the cast.").padding())}
  weak var panel=pop
  let key=castID
  let options=["Narrator"]+cast.speakers(dialogue)
  return AnyView(VStack(alignment:.leading,spacing:10){
   HStack{Text("Who speaks line \(id+1)?").font(.headline);Spacer();Button("Close"){panel?.close()}.keyboardShortcut(.cancelAction)}
   ScrollView{
    VStack(alignment:.leading,spacing:5){
     ForEach(options,id:\.self){r in
      Button(action:{panel?.close();if castID==key {chooseSpeaker(id,r)}}){
       HStack{Text(r).bold();Spacer();Text(labelFor(cast.voices[r] ?? voice)).foregroundStyle(.secondary).lineLimit(1)}.frame(maxWidth:.infinity).padding(5).contentShape(Rectangle())
      }.buttonStyle(.plain)
      Divider()
     }
    }
   }.frame(height:min(255,CGFloat(options.count)*36))
   Menu("Voice for this line only"){
    ForEach(names,id:\.self){v in Button(labelFor(v)){panel?.close();if castID==key {chooseSpeaker(id,"Narrator",v)}}}
   }
  }.padding(15).frame(width:350))
 }
 var reviewBar:some View{
  let pending=dialogue.filter{cast.role($0).isEmpty}
  return HStack{
   Label("\(pending.count) unresolved",systemImage:"questionmark.circle")
   Button("Next Unresolved"){
    if let l=pending.first(where:{$0.id>(activeQuote ?? -1)}) ?? pending.first {goToQuote(l.id)}
   }.disabled(pending.isEmpty).keyboardShortcut("j",modifiers:[.command])
   Spacer()
   if let i=activeQuote,dialogue.indices.contains(i){
    let r=cast.role(dialogue[i])
    let label=cast.lineVoices?[i].map(labelFor) ?? (r.isEmpty ? "Who speaks?":r)
    Menu{
     ForEach(["Narrator"]+cast.speakers(dialogue),id:\.self){name in
      Button(name+" • "+labelFor(cast.voices[name] ?? voice)){chooseSpeaker(i,name)}
     }
     Menu("Voice for this line only"){ForEach(names,id:\.self){v in Button(labelFor(v)){chooseSpeaker(i,"Narrator",v)}}}
     Button("Mark for review"){chooseSpeaker(i,"")}
    }label:{Text("#\(i+1) · "+label).lineLimit(1)}.frame(maxWidth:225)
   }else{Text("Click an underlined quote").font(.caption).foregroundStyle(.secondary)}
  }.disabled(busy)
 }
 func currentPauseBreaks()->[PauseBreak]{
  // Recorded scene offsets and chapter offsets are only valid while the text is the text they were found in.
  let valid = !importName.isEmpty && !chaptersStale && chapterKey==castKey(text)
  var scenes=[Int](),starts=[Int]()
  if valid{
   scenes=importScenes
   starts=chapters.filter{$0.included}.map{$0.start}
  }
  return pauseBreaks(text,scenes:scenes,chapters:starts,sceneMs:Int(pauseExtra[0]),chapterMs:Int(pauseExtra[1]),titleMs:Int(pauseExtra[2]))
 }
 func selectionStart()->Int?{
  let r=(text as NSString).range(of:selectedPassage)
  return r.location==NSNotFound ? nil:r.location
 }
 // MARK: Project (Panel)
 var projectPaths:ProjectPaths{ProjectPaths(root:root)}
 func enginePayload(_ audition:Bool,_ preview:String?,_ script:[[String:String]]?,_ previewBase:Int?)->Any{
  if let script{return script.map{span in var span=span;if let t=span["text"]{span["text"]=applyPronunciation(t,pronBook)};return span}}
  if audition{return NSNull()}
  let src=preview ?? text
  let base:Int? = preview==nil ? 0:previewBase
  if let base,let pieces=pausePieces(src,base:base,currentPauseBreaks()){
   return pauseSpans(pieces,voice:voice){applyPronunciation($0,pronBook)}
  }
  return applyPronunciation(src,pronBook)
 }
 // What a full narration (or full cast narration) would send to the engine right now.
 func fullRunPayload()->Any{
  if castEnabled,castID==castKey(text),!dialogue.isEmpty{
   return enginePayload(false,nil,cast.plan(dialogue,dialogue.indices,voice,names,currentPauseBreaks()),nil)
  }
  return enginePayload(false,nil,nil,nil)
 }
 func currentProject()->ProjectFile{
  let key=castKey(text)
  var p=ProjectFile()
  p.savedAt=Date();p.manuscript=text;p.voice=voice;p.values=values;p.advanced=advanced;p.pauseExtra=pauseExtra
  p.castFingerprint=key;p.castData=UserDefaults.standard.data(forKey:key);p.castEnabled=castEnabled;p.importName=importName
  p.quality=quality
  return p
 }
 func saveProjectNow(){
  guard projectReady,recoveryOffer==nil else{return}
  if projectWrite(currentProject(),projectPaths){projectSaved=Date()}
 }
 func scheduleAutosave(){
  guard projectReady,recoveryOffer==nil else{return}
  autosave?.cancel()
  let item=DispatchWorkItem{saveProjectNow()}
  autosave=item
  DispatchQueue.main.asyncAfter(deadline:.now()+0.8,execute:item)
 }
 func applyProject(_ p:ProjectFile){
  activeQuote=nil;selectedPassage=""
  if let d=p.castData,!p.castFingerprint.isEmpty,p.castFingerprint==castKey(p.manuscript){UserDefaults.standard.set(d,forKey:p.castFingerprint)}
  if names.contains(p.voice){voice=p.voice}
  if p.values.count==knobs.count,p.values.indices.allSatisfy({p.values[$0]>=knobs[$0].1 && p.values[$0]<=knobs[$0].2}){values=p.values}
  if p.advanced.count==advancedControls.count,p.advanced.indices.allSatisfy({p.advanced[$0]>=advancedControls[$0].1 && p.advanced[$0]<=advancedControls[$0].2}){advanced=p.advanced}
  if !p.pauseExtra.isEmpty{pauseExtra=pauseExtraClean(p.pauseExtra)}
  if let q=p.quality{quality=q.clamped()}
  text=p.manuscript
  if let r=loadImportRecord(),r.textKey==castKey(p.manuscript){
   chapters=r.chapters;chapterKey=r.textKey;importBlocks=r.blocks;importName=r.sourceName;importScenes=r.sceneBreaks ?? [];chaptersStale=false
  }else{
   chapters=[];chapterKey="";importBlocks=[];importName="";importScenes=[];chaptersStale=false
  }
 }
 func readLastTake()->LastTakeInfo?{
  let paths=projectPaths
  guard let data=try? Data(contentsOf:paths.lastTakeInfo),let info=try? makeProjectDecoder().decode(LastTakeInfo.self,from:data),
   let size=(try? fm.attributesOfItem(atPath:paths.lastTake.path))?[.size] as? Int,size==info.bytes else{return nil}
  return info
 }
 func writeLastTake(_ wav:Data,textKey:String)->(LastTakeInfo?,String){
  let paths=projectPaths
  var info=LastTakeInfo()
  info.savedAt=Date();info.bytes=wav.count;info.textKey=textKey;info.assemblyHash=readRunRecord(paths.run)?.assemblyHash
  do{
   try fm.createDirectory(at:paths.audio,withIntermediateDirectories:true)
   try wav.write(to:paths.lastTake,options:.atomic)
   try makeProjectEncoder().encode(info).write(to:paths.lastTakeInfo,options:.atomic)
   return (info,"")
  }catch{return (nil," · WARNING: the take could not be saved to the project ("+error.localizedDescription+")")}
 }
 // How many finished passage files the project folder holds right now (read from disk, not from the engine's report).
 func savedPassageCount()->Int{
  let files=(try? fm.contentsOfDirectory(at:projectPaths.passages,includingPropertiesForKeys:nil)) ?? []
  return files.filter{$0.pathExtension=="wav"}.count
 }
 func loadLastTake(){
  guard !busy,let data=try? Data(contentsOf:projectPaths.lastTake),let player=try? AVAudioPlayer(data:data) else{status="The saved take could not be opened.";return}
  audio?.stop();playing=false
  chapterData=data;take=data;isSample=false;audio=player;position=0
  status="Loaded the last saved take"
 }
 func startupProject(){
  let paths=projectPaths
  let savedCopy=projectRead(paths.file)
  switch recoveryDecision(current:text,saved:savedCopy){
  case .restore:
   if let savedCopy{applyProject(savedCopy);status="Recovered your manuscript and settings from the project file."}
  case .offer:
   recoveryOffer=savedCopy;showProject=true
  case .none:break
  }
  projectSaved=savedCopy?.savedAt
  runInfo=readRunRecord(paths.run)
  lastTake=readLastTake()
  qualityReport=readQualityReport(paths.quality)
  projectReady=true
  if let r=runInfo,r.state != "complete",let line=runStatus(r){status=line}
  if let t=lastTake,t.bytes<=150_000_000,t.textKey==castKey(text),take==nil,recoveryOffer==nil{
   if let data=try? Data(contentsOf:paths.lastTake),let player=try? AVAudioPlayer(data:data){chapterData=data;take=data;isSample=false;audio=player;position=0}
  }
 }
 func refreshProject(){
  runInfo=readRunRecord(projectPaths.run)
  lastTake=readLastTake()
  checkAudio()
 }
 func useSavedCopy(_ offer:ProjectFile){
  try? makeProjectEncoder().encode(currentProject()).write(to:projectPaths.backup,options:.atomic)
  recoveryOffer=nil
  applyProject(offer)
  saveProjectNow()
  status="Restored the saved project copy. Your previous text is kept as the earlier copy."
 }
 func keepCurrent(_ offer:ProjectFile){
  try? makeProjectEncoder().encode(offer).write(to:projectPaths.backup,options:.atomic)
  recoveryOffer=nil
  saveProjectNow()
  status="Kept the current text. The other copy is kept as the earlier copy."
 }
 func restoreEarlierCopy(){
  guard !busy,let earlier=projectRead(projectPaths.backup) else{return}
  let ask=NSAlert()
  ask.messageText="Restore the earlier copy?"
  ask.informativeText="Saved "+earlier.savedAt.formatted(date:.abbreviated,time:.shortened)+", \(countWords(earlier.manuscript)) words. Your current text and settings are kept as the earlier copy, so you can switch back."
  ask.addButton(withTitle:"Restore");ask.addButton(withTitle:"Cancel")
  guard ask.runModal() == .alertFirstButtonReturn else{return}
  let current=currentProject()
  applyProject(earlier)
  try? makeProjectEncoder().encode(current).write(to:projectPaths.backup,options:.atomic)
  saveProjectNow()
  status="Restored the earlier copy"
 }
 func showProjectFolder(){
  try? fm.createDirectory(at:projectPaths.base,withIntermediateDirectories:true)
  NSWorkspace.shared.activateFileViewerSelecting([projectPaths.base])
 }
 // Runs the engine in plan mode (STUDIO_PLAN) or clean-up mode (STUDIO_PRUNE). Neither renders any audio.
 func runStoreTool(_ mode:String,_ done:@escaping(AudioPlan?,String)->Void){
  guard ready,!busy,!planBusy,!text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return}
  planBusy=true
  let request:[Any]=[fullRunPayload(),voice]+(values+advanced).map{$0 as Any}
  let audioDir=projectPaths.audio
  let qualityEnv=quality.environmentValue()
  let scratch=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  DispatchQueue.global(qos:.utility).async{
   var plan:AudioPlan?=nil
   var note=""
   do{
    try fm.createDirectory(at:scratch,withIntermediateDirectories:true)
    var env=try engineEnvironment()
    env[mode]="1";env["STUDIO_AUDIO_DIR"]=audioDir.path
    if let qualityEnv{env["STUDIO_QUALITY"]=qualityEnv}
    let p=Process(),pipe=Pipe(),output=Pipe()
    p.executableURL=python;p.environment=env
    p.arguments=[Bundle.main.url(forResource:"engine",withExtension:"py")!.path,scratch.path]
    p.currentDirectoryURL=root
    p.standardInput=pipe;p.standardOutput=output;p.standardError=output
    let data=try JSONSerialization.data(withJSONObject:request)
    try p.run()
    try pipe.fileHandleForWriting.write(contentsOf:data);try pipe.fileHandleForWriting.close()
    let log=String(decoding:output.fileHandleForReading.readDataToEndOfFile(),as:UTF8.self)
    p.waitUntilExit()
    if p.terminationStatus==0,let d=try? Data(contentsOf:scratch.appendingPathComponent("plan.json")){plan=try? JSONDecoder().decode(AudioPlan.self,from:d)}
    else{note=String(log.suffix(200))}
   }catch{note=error.localizedDescription}
   try? fm.removeItem(at:scratch)
   DispatchQueue.main.async{planBusy=false;done(plan,note)}
  }
 }
 func checkAudio(){
  runStoreTool("STUDIO_PLAN"){plan,note in
   audioPlan=plan
   if plan==nil && !note.isEmpty{status="Could not check saved audio. "+note}
  }
 }
 func removeUnusedAudio(){
  guard !busy,!planBusy,let n=audioPlan,n.unusedFiles>0 else{return}
  let ask=NSAlert()
  ask.messageText="Remove outdated audio?"
  ask.informativeText="\(n.unusedFiles) saved passage file"+(n.unusedFiles==1 ? "":"s")+" ("+humanBytes(n.unusedBytes)+") no longer match the text or settings. Audio that is still used is kept. This cannot be undone."
  ask.addButton(withTitle:"Remove");ask.addButton(withTitle:"Cancel")
  guard ask.runModal() == .alertFirstButtonReturn else{return}
  runStoreTool("STUDIO_PRUNE"){plan,note in
   audioPlan=plan
   if let plan{status="Removed \(plan.removedFiles) outdated passage file"+(plan.removedFiles==1 ? "":"s")+" · freed "+humanBytes(plan.removedBytes)}
   else{status="Could not remove outdated audio. "+note}
  }
 }
 func clearProjectAudio(){
  guard !busy,!planBusy else{return}
  let ask=NSAlert()
  ask.messageText="Clear all saved project audio?"
  ask.informativeText="This removes every saved passage and the last take for this project. Your manuscript, voices and settings are not touched, and recordings you saved with Save Recording are kept. The next narration will be rendered from the start."
  ask.alertStyle = .warning
  ask.addButton(withTitle:"Clear Audio");ask.addButton(withTitle:"Cancel")
  guard ask.runModal() == .alertFirstButtonReturn else{return}
  let target=projectPaths.audio
  guard target.path.hasPrefix(root.path+"/") else{return}
  do{
   if fm.fileExists(atPath:target.path){try fm.removeItem(at:target)}
   audioPlan=nil;runInfo=nil;lastTake=nil;qualityReport=nil;status="Project audio cleared"
  }catch{status="Could not clear project audio. "+error.localizedDescription}
 }
 func projectRecoveryBox(_ offer:ProjectFile)->some View{
  GroupBox{
   VStack(alignment:.leading,spacing:8){
    Label("A different saved copy was found",systemImage:"exclamationmark.triangle").font(.headline)
    Text("The project file saved "+offer.savedAt.formatted(date:.abbreviated,time:.shortened)+" has \(countWords(offer.manuscript)) words; the text on screen has \(countWords(text)). This can happen after the app or the Mac stopped unexpectedly. Nothing has been overwritten. Choose which to use; the other one is kept as the earlier copy.").fixedSize(horizontal:false,vertical:true)
    HStack{
     Button("Use Saved Copy"){useSavedCopy(offer)}.buttonStyle(.borderedProminent)
     Button("Keep Current Text"){keepCurrent(offer)}
    }
   }.frame(maxWidth:.infinity,alignment:.leading)
  }
 }
 var projectTextBox:some View{
  let savedLine:String
  if let d=projectSaved{savedLine="Saved automatically · last saved "+d.formatted(date:.omitted,time:.standard)}else{savedLine="Saved automatically as you work."}
  let hasEarlier=fm.fileExists(atPath:projectPaths.backup.path)
  return GroupBox("Manuscript and settings"){
   VStack(alignment:.leading,spacing:8){
    Text(savedLine)
    Text("\(countWords(text)) words, with the voice, speed, pause and cast settings. Pronunciation and chapters are saved in their own files.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    HStack{
     Button("Restore Earlier Copy…"){restoreEarlierCopy()}.disabled(busy || !hasEarlier)
     Button("Show Project Folder"){showProjectFolder()}
    }
   }.frame(maxWidth:.infinity,alignment:.leading)
  }
 }
 var projectAudioBox:some View{
  let plan=audioPlan
  let line=runStatus(runInfo)
  let hideLive = busy && runInfo?.state=="running"
  var sizes=""
  if let plan{
   sizes=humanBytes(plan.storeBytes)+" saved"
   if plan.unusedFiles>0{sizes+=" · \(plan.unusedFiles) unused passage file"+(plan.unusedFiles==1 ? "":"s")+" ("+humanBytes(plan.unusedBytes)+")"}
  }
  return GroupBox("Generated audio"){
   VStack(alignment:.leading,spacing:8){
    HStack{if planBusy{ProgressView().controlSize(.small)};Text(audioSummary(plan)).fixedSize(horizontal:false,vertical:true)}
    if let line,!hideLive{Text(line).font(.callout).foregroundStyle(runInfo?.state=="complete" ? Color.secondary : Color.primary).fixedSize(horizontal:false,vertical:true)}
    if !sizes.isEmpty{Text(sizes).font(.caption).foregroundStyle(.secondary)}
    Text("Generate Narration reuses every passage that is still up to date, so an interrupted or edited project only renders what is missing or outdated.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    HStack{
     Button("Check Audio"){checkAudio()}.disabled(busy || planBusy || !ready || text.isEmpty)
     Button("Remove Outdated Audio…"){removeUnusedAudio()}.disabled(busy || planBusy || (audioPlan?.unusedFiles ?? 0)==0)
     Button("Clear Project Audio…"){clearProjectAudio()}.disabled(busy || planBusy)
    }
   }.frame(maxWidth:.infinity,alignment:.leading)
  }
 }
 var projectTakeBox:some View{
  let freshness=takeFreshness(lastTake,textKey:castKey(text),plan:audioPlan)
  var savedLine="No take has been saved yet."
  if let t=lastTake{savedLine="Saved "+t.savedAt.formatted(date:.abbreviated,time:.shortened)+" · "+humanBytes(t.bytes)}
  return GroupBox("Last take"){
   VStack(alignment:.leading,spacing:8){
    Text(savedLine)
    Text(takeFreshnessText(freshness)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    Button("Load Last Take"){loadLastTake()}.disabled(busy || lastTake==nil)
   }.frame(maxWidth:.infinity,alignment:.leading)
  }
 }
 var projectQualityBox:some View{
  let lines=qualityLines(qualityReport)
  return GroupBox("Finishing (optional)"){
   VStack(alignment:.leading,spacing:8){
    Text("Applied when the full narration is put together. Your saved passages are never changed, so switching a choice off brings back the original audio. Previews and auditions are not finished.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    Toggle("Level the loudness",isOn:$quality.loudnessOn)
    if quality.loudnessOn{
     HStack{Text("Target level");Spacer();Text("\(Int(quality.targetDb)) dB").monospacedDigit().bold()}
     Slider(value:$quality.targetDb,in:(-26.0)...(-14.0),step:1).accessibilityLabel("Loudness target")
     HStack{Text("Peak ceiling");Spacer();Text("\(Int(quality.ceilingDb)) dB").monospacedDigit().bold()}
     Slider(value:$quality.ceilingDb,in:(-9.0)...(-1.0),step:1).accessibilityLabel("Peak ceiling")
     Text("This is the average level of the speech, not a broadcast loudness (LUFS) reading. A common audiobook aim is about -20 dB with peaks no higher than -3 dB. Check your publisher's own rules.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    }
    Toggle("Trim long silence at the end of passages",isOn:$quality.trimOn)
    Toggle("Flag possible stray sounds (report only)",isOn:$quality.detectOn)
    if !lines.isEmpty{
     Divider()
     Text("Last finished take").font(.subheadline.bold())
     ForEach(Array(lines.enumerated()),id:\.offset){item in Text(item.element).font(.callout).fixedSize(horizontal:false,vertical:true)}
    }
    Text("Changing these marks the last take as outdated but renders nothing again. Generate Narration puts the take together again from the saved passages.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
   }.frame(maxWidth:.infinity,alignment:.leading)
  }
 }
 var projectPanel:some View{
  VStack(alignment:.leading,spacing:12){
   HStack{Text("Project").font(.title.bold());Spacer();Button("Done"){showProject=false}.keyboardShortcut(.cancelAction)}
   Text("This is your working copy. The manuscript, voice, cast and pause settings, and the audio you generate are saved automatically and kept until you clear them. It is a production workspace, not a library: use Save Recording to keep a finished file.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
   if let offer=recoveryOffer{projectRecoveryBox(offer)}
   ScrollView{VStack(alignment:.leading,spacing:12){
    projectTextBox
    projectAudioBox
    projectTakeBox
    projectQualityBox
   }}
  }.padding(20).frame(width:540).frame(minHeight:420,maxHeight:700)
 }
 // MARK: Project (Panel) end
 func chapterRecord()->ImportRecord {
  ImportRecord(sourceName:importName,importedAt:Date(),textKey:chapterKey,blocks:importBlocks,chapters:chapters,sceneBreaks:importScenes)
 }
 func loadDocument(_ url:URL){
  guard !busy else{return}
  do{
   var body="",blocks=[DocBlock](),found=[ChapterMark](),scenes=[Int](),note=""
   if url.pathExtension.lowercased()=="docx" {
    do{let r=try importWord(url);body=r.text;blocks=r.blocks;found=r.chapters;scenes=r.scenes}
    catch{body=try manuscript(url);found=detectChapters(inPlainText:body);note=" · plain text only ("+error.localizedDescription+")"}
   }else{
    body=try manuscript(url);found=detectChapters(inPlainText:body)
   }
   guard !body.isEmpty else{status="No readable text in this document";return}
   if !text.isEmpty && text != body {
    let confirm=NSAlert()
    confirm.messageText="Replace the current manuscript?"
    confirm.informativeText="You can restore the previous text with Undo Import. The original file stays unchanged."
    confirm.addButton(withTitle:"Import");confirm.addButton(withTitle:"Cancel")
    guard confirm.runModal() == .alertFirstButtonReturn else{return}
   }
   activeQuote=nil;selectedPassage=""
   priorImport=chapterRecord();priorText=text
   text=body
   importName=url.lastPathComponent;importBlocks=blocks;importScenes=scenes;chapters=found;chapterKey=castKey(body);chaptersStale=false
   saveImportRecord(chapterRecord())
   status="Imported "+url.lastPathComponent+" · \(found.count) chapter"+(found.count==1 ? "":"s")+" found"+note
  }catch{status="Could not read document. "+error.localizedDescription}
 }
 func showChapter(_ c:ChapterMark){
  let length=(text as NSString).length
  let start=min(max(c.start,0),length)
  reveal=RevealRequest(token:reveal.token+1,range:NSRange(location:start,length:min(c.title.utf16.count,length-start)))
  showChapters=false
 }
 func addChapterFromSelection(){
  let ns=text as NSString
  let found=ns.range(of:selectedPassage)
  guard !selectedPassage.isEmpty,found.location != NSNotFound else{status="Select text on one line first";return}
  let line=ns.lineRange(for:NSRange(location:found.location,length:0))
  guard !chapters.contains(where:{$0.start==line.location}) else{status="That line is already a chapter";return}
  var title=ns.substring(with:line).trimmingCharacters(in:.whitespacesAndNewlines)
  if title.count>80 {title=String(title.prefix(80))}
  chapters.append(ChapterMark(title:title,start:line.location,source:"manual",confidence:"you"))
  chapters.sort{$0.start<$1.start}
  if chapterKey.isEmpty {chapterKey=castKey(text)}
 }
 func redetectChapters(){
  if !chaptersStale && !importBlocks.isEmpty {chapters=buildNarration(importBlocks).1}
  else {chapters=detectChapters(inPlainText:text)}
  chapterKey=castKey(text);chaptersStale=false
  status="\(chapters.count) chapter"+(chapters.count==1 ? "":"s")+" found"
 }
 func refreshPron(){
  pronFound=pronAnalyze(text,pronBook).occurrences
 }
 func pronChoice(_ o:PronOccurrence)->Binding<Int>{
  Binding(get:{
   switch pronBook.overrides.first(where:{$0.word==o.word && $0.context==o.key})?.choice{
   case .a:return 1
   case .b:return 2
   case .leave:return 3
   case nil:return 0
   }
  },set:{v in
   pronBook.overrides.removeAll{$0.word==o.word && $0.context==o.key}
   let choices:[Int:SenseChoice]=[1:.a,2:.b,3:.leave]
   if let c=choices[v]{pronBook.overrides.append(OccurrenceOverride(word:o.word,context:o.key,choice:c))}
  })
 }
 func showPronOccurrence(_ o:PronOccurrence){
  let length=(text as NSString).length
  guard o.range.location+o.range.length<=length else{refreshPron();return}
  reveal=RevealRequest(token:reveal.token+1,range:o.range)
  showPron=false
 }
 func pronModeName(_ m:HeteronymMode)->String{
  switch m{
  case .auto:return "Automatic. Leave unsure ones as written"
  case .autoA:return "Automatic. Unsure ones use A"
  case .autoB:return "Automatic. Unsure ones use B"
  case .alwaysA:return "Always A"
  case .alwaysB:return "Always B"
  case .off:return "Off. Never change this word"
  }
 }
 func pronRow(_ o:PronOccurrence)->some View{
  let set=pronBook.heteronyms.first{$0.word==o.word}
  return HStack(alignment:.top){
   VStack(alignment:.leading,spacing:2){
    Text(o.snippet).fixedSize(horizontal:false,vertical:true)
    Text(o.note+(o.spoken.isEmpty ? "":" · says \"\(o.spoken)\"")).font(.caption).foregroundStyle(.secondary)
   }
   Spacer()
   Picker("Pronunciation of \(o.original)",selection:pronChoice(o)){
    Text("Automatic").tag(0)
    Text("A: "+(set?.aLabel ?? "")).tag(1)
    Text("B: "+(set?.bLabel ?? "")).tag(2)
    Text("Leave as written").tag(3)
   }.labelsHidden().frame(width:270)
   Button("Show"){showPronOccurrence(o)}
  }
 }
 var pronTextTab:some View{
  let unsure=pronFound.filter{$0.unsure}.count
  let rows=pronFound.filter{!pronOnlyReview || $0.unsure || $0.overridden}
  return VStack(alignment:.leading,spacing:8){
   HStack{
    Toggle("Only show words that need a decision",isOn:$pronOnlyReview)
    Spacer()
    Button("Rescan"){refreshPron()}
   }
   Text("\(pronFound.count) tricky word\(pronFound.count==1 ? "":"s") found in the manuscript · \(unsure) unsure").foregroundStyle(.secondary)
   if rows.isEmpty{
    Text(pronFound.isEmpty ? "No read, lead, close or wind found." : "Nothing needs a decision. Turn the switch off to see every tricky word.").font(.headline)
   }else{
    ScrollView{
     LazyVStack(alignment:.leading,spacing:10){
      ForEach(rows.prefix(300)){o in pronRow(o)}
      if rows.count>300{Text("Showing the first 300 of \(rows.count).").foregroundStyle(.secondary)}
     }.padding(.vertical,4)
    }
   }
  }
 }
 var pronWordsTab:some View{
  VStack(alignment:.leading,spacing:8){
   Text("Names and unusual words. Type the word as it appears, then how it should sound. Matching ignores capitals unless you tick Match case, and finds whole words only.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
   ScrollView{
    LazyVStack(alignment:.leading,spacing:8){
     ForEach($pronBook.entries){$e in
      HStack{
       Toggle("Use",isOn:$e.enabled).labelsHidden()
       TextField("Word or name",text:$e.word)
       Text("says").foregroundStyle(.secondary)
       TextField("Sounds like",text:$e.spoken)
       Toggle("Match case",isOn:$e.matchCase)
       Button("Remove"){pronBook.entries.removeAll{$0.id==e.id}}
      }
     }
    }.padding(.vertical,4)
   }
   Button("Add Word"){pronBook.entries.append(PronEntry(word:"",spoken:""))}
  }
 }
 var pronHeteronymTab:some View{
  VStack(alignment:.leading,spacing:8){
   Text("Words that can sound two ways. The app picks A or B from the surrounding words. You can change the respelling for each sound; leave it empty to keep the word as written.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
   ScrollView{
    VStack(alignment:.leading,spacing:16){
     ForEach($pronBook.heteronyms){$h in
      VStack(alignment:.leading,spacing:6){
       HStack{
        Text(h.word).font(.headline)
        Spacer()
        Picker("When unsure",selection:$h.mode){
         ForEach(HeteronymMode.allCases,id:\.self){m in Text(pronModeName(m)).tag(m)}
        }.frame(width:380)
       }
       HStack{
        Text("A").bold()
        TextField("Meaning of A",text:$h.aLabel)
        Text("says").foregroundStyle(.secondary)
        TextField("Sounds like",text:$h.aSpoken).frame(width:120)
       }
       HStack{
        Text("B").bold()
        TextField("Meaning of B",text:$h.bLabel)
        Text("says").foregroundStyle(.secondary)
        TextField("Sounds like",text:$h.bSpoken).frame(width:120)
       }
      }
     }
    }.padding(.vertical,4)
   }
   Button("Reset Tricky Words to Defaults"){pronBook.heteronyms=defaultHeteronyms()}
  }
 }
 var pronPanel:some View{
  VStack(alignment:.leading,spacing:12){
   HStack{
    Text("Pronunciation").font(.title.bold())
    Spacer()
    Toggle("Use when narrating",isOn:$pronBook.enabled)
    Button("Done"){showPron=false}.keyboardShortcut(.cancelAction)
   }
   Picker("Section",selection:$pronTab){
    Text("In this text").tag(0)
    Text("My words").tag(1)
    Text("Tricky words").tag(2)
   }.pickerStyle(.segmented).labelsHidden()
   if pronTab==0{pronTextTab}else if pronTab==1{pronWordsTab}else{pronHeteronymTab}
   Divider()
   VStack(alignment:.leading,spacing:6){
    Text("Try it").font(.headline)
    TextField("Type a sentence",text:$pronSample)
    Text("Spoken as: "+applyPronunciation(pronSample,pronBook)).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
    HStack{
     Button("Hear It"){generate(false,preview:pronSample)}.disabled(busy || installing || pronSample.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
     Text(status).foregroundStyle(.secondary)
    }
   }
  }.padding(22).frame(width:820,height:640)
 }

 var chapterPanel:some View{
  VStack(alignment:.leading,spacing:12){
   HStack{Text("Chapters").font(.title.bold());Spacer();Button("Done"){showChapters=false}.keyboardShortcut(.cancelAction)}
   Text(chaptersStale ? "The text changed after chapters were found, so positions may be wrong. Choose Detect Again." : "Check the chapters found in your manuscript. Untick any that are not chapters, rename them, or add one from selected text.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
   if chapters.isEmpty {
    Text("No chapters found yet.").font(.headline)
   }else{
    ScrollView{
     LazyVStack(alignment:.leading,spacing:8){
      ForEach($chapters){$c in
       HStack{
        Toggle("Include chapter "+c.title,isOn:$c.included).labelsHidden()
        TextField("Chapter title",text:$c.title)
        Text(c.source+" · "+c.confidence).font(.caption).foregroundStyle(.secondary)
        Button("Show"){showChapter(c)}
        Button("Remove"){chapters.removeAll{$0.id==c.id}}
       }
      }
     }.padding(.vertical,4)
    }.frame(minHeight:240)
   }
   HStack{
    Button("Add From Selection"){addChapterFromSelection()}.disabled(selectedPassage.isEmpty)
    Button("Detect Again"){redetectChapters()}
    Spacer()
    Text("\(chapters.filter{$0.included}.count) of \(chapters.count) included").foregroundStyle(.secondary)
   }
  }.padding(22).frame(width:660,height:480)
 }
 func chooseDocument(){
  let panel=NSOpenPanel()
  panel.allowedContentTypes=["docx","doc","txt","rtf"].compactMap{UTType(filenameExtension:$0)}
  panel.allowsMultipleSelection=false
  if panel.runModal() == .OK,let url=panel.url {loadDocument(url)}
 }
 func restoreChapter(){
  guard let d=chapterData,let a=try? AVAudioPlayer(data:d) else{return}
  audio?.stop();playing=false;audio=a;take=d;position=0;isSample=false;status="Narration ready"
 }
 @LocalState var job:URL?
 @LocalState var stopping=false
 @LocalState var ready=installed()
 @LocalState var installing=false
 func setup(){
  #if DEV
  status="Development build: setup is disabled so the shared Python environment is never modified."
  return
  #endif
  installing=true;status="Preparing setup…"
  DispatchQueue.global(qos:.userInitiated).async {
   do{
    let p=Process(),out=Pipe()
    p.executableURL=URL(fileURLWithPath:"/bin/bash")
    guard let setupURL=Bundle.main.url(forResource:"setup",withExtension:"sh") else{throw CocoaError(.fileNoSuchFile)}
    p.arguments=[setupURL.path,root.path];p.standardOutput=out;p.standardError=out
    try p.run()
    var report=""
    while true {
     let d=out.fileHandleForReading.availableData
     if d.isEmpty{break}
     let line=String(decoding:d,as:UTF8.self)
     report+=line
     if line.hasPrefix("Installing") || line.hasPrefix("Downloading setup") {
      DispatchQueue.main.async{status=String(line.prefix(70))}
     }
    }
    p.waitUntilExit()
    let error=String(report.suffix(220))
    DispatchQueue.main.async{installing=false;ready=installed();status=ready ? "Ready · First generation downloads the voice model." : "Setup failed. "+error}
   }catch{DispatchQueue.main.async{installing=false;status=error.localizedDescription}}
  }
 }
 func stop(){
  guard let dir=job,busy,!stopping else{return}
  do{try Data().write(to:dir.appendingPathComponent("stop"));stopping=true;status="Stopping…"}
  catch {status="Could not stop. "+error.localizedDescription}
 }
 func finish()->Bool{
  let cancelled=stopping
  if let dir=job {try? fm.removeItem(at:dir)}
  busy=false;stopping=false;job=nil
  let wasFull=fullRun;fullRun=false
  if wasFull{runInfo=readRunRecord(projectPaths.run)}
  if cancelled {status="Stopped · Manuscript unchanged"+(wasFull ? " · finished passages are saved":"")}
  return cancelled
 }
 @LocalState var castOpen=false
 @LocalState var cast=Casting()
 @LocalState var dialogue=[Speech]()
 @LocalState var castID=""
 @LocalState var reviewOnly=true
 @LocalState var addition=""
 @LocalState var castEnabled=false
 @LocalState var previewStart=0
 func scan(rescan:Bool=false,automatic:Bool=false){
  reviewOnly=true
  let key=castKey(text)
  if key==castID {
   if rescan {
    dialogue=scanDialogue(text,cast)
    status="Rescanned · Manual choices kept"
   }
   return
  }
  castID=key
  cast=UserDefaults.standard.data(forKey:key).flatMap{try? JSONDecoder().decode(Casting.self,from:$0)} ?? Casting()
  dialogue=scanDialogue(text,cast)
  previewStart=0;castEnabled = !automatic && !dialogue.isEmpty
 }
 func persist(_ c:Casting){
  if !castID.isEmpty,let data=try? JSONEncoder().encode(c){UserDefaults.standard.set(data,forKey:castID)}
 }
 func runCast(_ preview:Bool){
  guard castID==castKey(text),!dialogue.isEmpty else{return}
  let r=preview ? previewStart..<min(previewStart+3,dialogue.count):dialogue.indices
  let plan=cast.plan(dialogue,r,voice,names,currentPauseBreaks())
  generate(false, preview:preview ? "Cast preview":nil, script:plan)
 }
 func previewSelection(){
  guard !selectedPassage.isEmpty else{return}
  guard castEnabled,castID==castKey(text),!dialogue.isEmpty else {generate(preview:selectedPassage,previewBase:selectionStart());return}
  let selected=(text as NSString).range(of:selectedPassage)
  let ids=dialogue.indices.filter{let s=dialogue[$0].span;return s.location >= selected.location && NSMaxRange(s) <= NSMaxRange(selected)}
  guard let first=ids.first,let last=ids.last else {generate(preview:selectedPassage,previewBase:selectionStart());return}
  let plan=cast.plan(dialogue,first..<(last+1),voice,names,currentPauseBreaks())
  generate(false,preview:"Cast selection preview",script:plan)
 }
 func roleCard(_ role:String,_ roles:[String],_ examples:[Speech])->some View{
  VStack(alignment:.leading,spacing:6){
   HStack{
    Text(role).font(.headline)
    Spacer()
    Text("\(examples.count) lines").font(.caption).foregroundStyle(.secondary)
    Menu{
     ForEach(roles.filter{$0 != role},id:\.self){target in
      Button("Merge into "+target){cast.aliases[role]=target}
     }
    }label:{Image(systemName:"person.2")}.menuStyle(.borderlessButton).frame(width:38).disabled(roles.count<2).help("Merge names")
   }
   if let first=examples.first {Text(first.quote).lineLimit(2).font(.callout).foregroundStyle(.secondary)}
   Picker("Voice for "+role,selection:Binding(get:{let v=cast.voices[role] ?? "";return names.contains(v) ? v:""},set:{cast.voices[role]=$0})){
    Text("Use narrator").tag("")
    ForEach(names,id:\.self){Text(labelFor($0)).tag($0)}
   }.labelsHidden().id(voiceLabels)
  }.padding(12).background(.background,in:RoundedRectangle(cornerRadius:10))
 }
 func dialogueRow(_ line:Speech,_ roles:[String])->some View{
  let role=cast.role(line)
  let suggestion=cast.canonical(line.guess)
  return VStack(alignment:.leading,spacing:7){
   HStack{
    Text("#\(line.id+1)").monospacedDigit().foregroundStyle(.secondary)
    Picker("Speaker",selection:Binding(get:{cast.lineVoices?[line.id] == nil ? cast.role(line) : "@single"},set:{if $0 != "@single" {chooseSpeaker(line.id,$0)}})){
     if cast.lineVoices?[line.id] != nil {Text("Line voice").tag("@single")}
     Text("Needs Review").tag("")
     Text("Narrator").tag("Narrator")
     ForEach(roles,id:\.self){Text($0).tag($0)}
    }.labelsHidden().frame(maxWidth:195)
    if let specific=cast.lineVoices?[line.id] {Text(labelFor(specific)).font(.caption).lineLimit(1)}
    else if !role.isEmpty && !line.reason.isEmpty {Text(line.reason).font(.caption).foregroundStyle(.secondary)}
    if role.isEmpty && !suggestion.isEmpty {Button("Use "+suggestion){chooseSpeaker(line.id,suggestion)}}
    Spacer()
    Button("In text"){goToQuote(line.id);castOpen=false}.help("Find this quote in the manuscript")
    Button(previewStart==line.id ? "✓ Preview start":"Start here"){previewStart=line.id}
   }
   let before=line.before.trimmingCharacters(in:.whitespacesAndNewlines)
   let after=line.after.trimmingCharacters(in:.whitespacesAndNewlines)
   if !before.isEmpty {Text(String(before.suffix(110))).font(.callout).foregroundStyle(.secondary)}
   Text(line.quote).font(.system(size:17,weight:.medium)).fixedSize(horizontal:false,vertical:true)
   if !after.isEmpty {Text(String(after.prefix(110))).font(.callout).foregroundStyle(.secondary)}
  }.frame(maxWidth:.infinity,alignment:.leading).padding(14).background(.background,in:RoundedRectangle(cornerRadius:12))
 }
 var castWorkspace:some View{
  let roles=cast.speakers(dialogue)
  let groups=Dictionary(grouping:dialogue,by:{cast.role($0)})
  let pending=groups[""] ?? []
  return VStack(spacing:0){
   HStack{
    Button("Manuscript",systemImage:"chevron.left"){castOpen=false}
    Text("Cast").font(.title.bold())
    Spacer()
    Text("\(roles.count) speakers + narrator  ·  \(dialogue.count) dialogue lines  ·  \(pending.count) to review").monospacedDigit()
   }.padding(18)
   Divider()
   HStack(spacing:0){
    VStack(alignment:.leading,spacing:10){
     Text("Narrator").font(.headline)
     Picker("Narrator",selection:$voice){ForEach(names,id:\.self){Text(labelFor($0)).tag($0)}}.labelsHidden().id(voiceLabels)
     HStack{
      TextField("Character name",text:$addition)
      Button("Add"){
       let n=addition.trimmingCharacters(in:.whitespacesAndNewlines)
       if !n.isEmpty && n != "Narrator" && !roles.contains(n){cast.extra.append(n)}
       addition=""
      }.disabled(addition.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
     }
     ScrollView{
      LazyVStack(alignment:.leading,spacing:10){
       ForEach(roles,id:\.self){r in roleCard(r,roles,groups[r] ?? [])}
       ForEach(cast.aliases.keys.sorted(),id:\.self){a in
        Button("Unmerge "+a+" from "+cast.canonical(a)){cast.aliases.removeValue(forKey:a)}
       }
      }
     }
     libraryButtons
    }.padding(16).frame(width:320).background(.regularMaterial)
    Divider()
    VStack(alignment:.leading,spacing:10){
     HStack{
      Text("Dialogue").font(.title2.bold())
      Text("Showing \(reviewOnly ? pending.count : dialogue.count) of \(dialogue.count)").font(.callout).monospacedDigit()
      Spacer()
      Button("Rescan",systemImage:"arrow.clockwise"){scan(rescan:true)}.help("Check the current manuscript again and keep manual speaker choices")
      Toggle("Needs Review",isOn:$reviewOnly).toggleStyle(.switch)
     }
     Text("Check suggested speakers before recording. The narrator reads unassigned lines and all text outside quotes.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
     if dialogue.isEmpty {
      ContentUnavailableView("No quoted dialogue found",systemImage:"text.quote",description:Text("Use matching quotation marks within each paragraph."))
     } else if reviewOnly && pending.isEmpty {
      ContentUnavailableView("No lines need review",systemImage:"checkmark.circle",description:Text("Turn off Needs Review to see all dialogue."))
     } else {
      ScrollView{LazyVStack(spacing:10){ForEach(reviewOnly ? pending:dialogue){l in dialogueRow(l,roles)}}}
     }
    }.padding(18)
   }.disabled(busy)
   Divider()
   HStack{
    Text(status).lineLimit(2)
    Spacer()
    if busy {ProgressView().controlSize(.small);Button("Stop"){stop()}.disabled(stopping).keyboardShortcut(.cancelAction)}
    else{
     Button(playing ? "Pause":"Play"){if playing {audio?.pause()}else{audio?.currentTime=position;audio?.play()};playing.toggle()}.disabled(audio==nil)
     Button("Preview Conversation"){runCast(true)}.disabled(dialogue.isEmpty || !ready).help("Read up to three dialogue lines starting at the chosen line")
     Button("Generate Cast"){castEnabled=true;runCast(false);castOpen=false}.buttonStyle(.borderedProminent).disabled(dialogue.isEmpty || !ready)
    }
   }.padding(16)
  }.background(Color(nsColor:.windowBackgroundColor))
 }

 func generate(_ audition:Bool=false, preview:String?=nil, script:[[String:String]]?=nil, previewBase:Int?=nil){
  if let preview,preview.isEmpty{return}
  let sample=audition || preview != nil
  guard ready,!busy,!planBusy else{if planBusy{status="Checking saved audio. Try again in a moment."};return}
  let dir=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  do{try fm.createDirectory(at:dir,withIntermediateDirectories:true)}
  catch{status=error.localizedDescription;return}
  job=dir;stopping=false
  fullRun = !sample
  let generatedKey = sample ? "":castKey(text)
  busy=true; status="Generating locally…";audio?.stop();playing=false
  let payload=enginePayload(audition,preview,script,previewBase)
  let request:[Any] = [payload,voice] + (values+advanced).map{$0 as Any}
  let qualityEnv=sample ? nil:quality.environmentValue()
  DispatchQueue.global(qos:.userInitiated).async {
   do {

    let p=Process(), pipe=Pipe(), output=Pipe()
    p.executableURL=python
    var env=try engineEnvironment()
    // Only a full narration is kept as a project; previews and auditions are not saved.
    if !sample{env["STUDIO_AUDIO_DIR"]=projectPaths.audio.path;if let qualityEnv{env["STUDIO_QUALITY"]=qualityEnv}}
    p.environment=env
    p.arguments=[Bundle.main.url(forResource:"engine",withExtension:"py")!.path,dir.path]
    p.currentDirectoryURL=root
    p.standardInput=pipe;p.standardOutput=output;p.standardError=output
    let data=try JSONSerialization.data(withJSONObject:request)
    try p.run()
    try pipe.fileHandleForWriting.write(contentsOf:data);try pipe.fileHandleForWriting.close()
    var report=""
    while true {
     let bytes=output.fileHandleForReading.availableData
     if bytes.isEmpty {break}
     let update=String(decoding:bytes,as:UTF8.self)
     report+=update
     if update.hasPrefix("Passage "){ DispatchQueue.main.async{if !stopping {status=update.trimmingCharacters(in:.whitespacesAndNewlines)}} }
    }
    let log=String(report.split(separator:"\n").last ?? "")
    p.waitUntilExit()
    guard p.terminationStatus==0 else {DispatchQueue.main.async{if !finish(){status="Generation failed. "+String(log.suffix(250))}};return}
    let wav=try Data(contentsOf:dir.appendingPathComponent("take.wav"))
    let player=try AVAudioPlayer(data:wav)
    let outcome:(LastTakeInfo?,String)
    if sample{outcome=(nil,"")}
    else{
     let r=writeLastTake(wav,textKey:generatedKey)
     let n=savedPassageCount()
     outcome=(r.0,r.1+(n>0 ? " · \(n) passage file"+(n==1 ? "":"s")+" saved in the project":" · WARNING: no passage audio was saved in the project folder"))
    }
    let savedTake=outcome.0,saveNote=outcome.1
    DispatchQueue.main.async{guard !finish() else{return};if let savedTake{lastTake=savedTake};if !sample {chapterData=wav};isSample=sample;take=wav;audio=player;position=0;status=(audition ? "Audition · " : script != nil ? (sample ? "Cast preview · ":"Cast · ") : preview != nil ? "Selection · " : "")+log+saveNote;if !sample{qualityReport=readQualityReport(projectPaths.quality);checkAudio()}}
   } catch {DispatchQueue.main.async{if !finish(){status=error.localizedDescription}}}
  }
 }
 func store(){
  do {
   let title=clean(filename)
   let url=saved.appendingPathComponent((title.isEmpty ? "Narration_\(Int(Date().timeIntervalSince1970))":title)+".wav")
   try take?.write(to:url,options:.withoutOverwriting);status="Saved "+url.lastPathComponent
  }catch{status=error.localizedDescription}
 }
 func chooseExplorerFiles(){
  let open=NSOpenPanel();open.allowedContentTypes=[.audio];open.canChooseFiles=true;open.canChooseDirectories=true;open.allowsMultipleSelection=true
  guard open.runModal() == .OK else{return};var urls=[URL]()
  for u in open.urls {if u.hasDirectoryPath {if let e=fm.enumerator(at:u,includingPropertiesForKeys:nil,options:[.skipsHiddenFiles]) {for case let f as URL in e where f.pathExtension.lowercased()=="wav" {urls.append(f)}}} else if u.pathExtension.lowercased()=="wav" {urls.append(u)}}
  let existing=(try? fm.contentsOfDirectory(at:voices,includingPropertiesForKeys:nil))?.filter{$0.pathExtension.lowercased()=="wav"} ?? []
  let hashes=Set(existing.compactMap{try? SHA256.hash(data:Data(contentsOf:$0)).map{String(format:"%02x",$0)}.joined()});var seen=hashes
  explorerItems=urls.sorted{$0.path.localizedCaseInsensitiveCompare($1.path) == .orderedAscending}.map{u in
   let h=(try? SHA256.hash(data:Data(contentsOf:u)).map{String(format:"%02x",$0)}.joined()) ?? ""
   let d = !h.isEmpty && !seen.insert(h).inserted
   return ExplorerItem(url:u,originalFilename:u.lastPathComponent,name:String(u.deletingPathExtension().lastPathComponent.prefix(100)),licenseNote:sourceLicenseNote(u),duplicate:d)
  }
  explorerStatus=explorerItems.isEmpty ? "No WAV files selected." : "Found \(explorerItems.count) WAV recording"+(explorerItems.count==1 ? "":"s")+"."
 }
 func loadRemoteVoices(){
  remoteLoading=true;explorerStatus="Loading Kyutai voice donations…";let u=URL(string:"https://huggingface.co/api/models/kyutai/tts-voices/tree/main/voice-donations?recursive=true&expand=false")!
  URLSession.shared.dataTask(with:u){data,_,error in DispatchQueue.main.async {remoteLoading=false;guard let data,error==nil,let entries=try? JSONDecoder().decode([HFEntry].self,from:data) else {explorerStatus="Unable to load the Kyutai voice list.";return};remoteVoices=entries.filter{$0.type=="file" && $0.path.lowercased().hasSuffix("_enhanced.wav")}.map{RemoteVoice(id:$0.path,path:$0.path,size:$0.size)}.sorted{$0.path.localizedCaseInsensitiveCompare($1.path) == .orderedAscending};explorerStatus="Loaded \(remoteVoices.count) cleaned WAV voices. Select one to audition."}}.resume()
 }
 func stageRemote(_ remote:RemoteVoice){
  explorerPlayer?.stop(); explorerPlayer=nil
  // Clear remote samples left by an older Explorer window so a fresh preview
  // cannot inherit the previous append-on-preview behavior.
  let oldRemote=explorerItems.filter{$0.licenseNote.contains("huggingface.co/kyutai/tts-voices")}
  for item in oldRemote { try? fm.removeItem(at:item.url) }
  explorerItems.removeAll{$0.licenseNote.contains("huggingface.co/kyutai/tts-voices")}
  if let old=explorerPreview { try? fm.removeItem(at:old.url); explorerPreview=nil }
  explorerStatus="Downloading sample…"
  var request=URLRequest(url:remote.sourceURL,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:90)
  request.setValue("ChatterStudio Voice Explorer",forHTTPHeaderField:"User-Agent")
  URLSession.shared.downloadTask(with:request){url,response,error in
   DispatchQueue.main.async {
    if let error {explorerStatus="Download failed: \(error.localizedDescription)";return}
    if let http=response as? HTTPURLResponse,!(200...299).contains(http.statusCode) {explorerStatus="Download failed: server returned \(http.statusCode).";return}
    guard let url else {explorerStatus="Download failed: no file was returned.";return}
    do {
     let bytes=try Data(contentsOf:url)
     guard bytes.count>44,bytes.prefix(4)==Data("RIFF".utf8),bytes[8..<12]==Data("WAVE".utf8) else {explorerStatus="Download failed: the server did not return a WAV file.";return}
     let copied=fm.temporaryDirectory.appendingPathComponent("ChatterStudio-Voice-\(UUID().uuidString)-\(remote.filename)")
     try bytes.write(to:copied,options:.atomic)
     let hash=SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined()
     let duplicate=explorerItems.contains{(try? SHA256.hash(data:Data(contentsOf:$0.url)).map{String(format:"%02x",$0)}.joined())==hash}
     explorerPreview=ExplorerItem(url:copied,originalFilename:remote.filename,name:String(remote.filename.dropLast(4).prefix(100)),licenseNote:"Source: \(remote.sourceURL.absoluteString) · CC0 voice-donations folder",duplicate:duplicate)
     explorerStatus="Sample ready. Play it, then add it to Selected recordings if you want to import it."
    } catch {explorerStatus="Unable to prepare sample: \(error.localizedDescription)"}
   }
  }.resume()
 }
 func addExplorerPreview(){
  guard let item=explorerPreview else{return}
  if !explorerItems.contains(where:{$0.originalFilename==item.originalFilename && $0.licenseNote==item.licenseNote}) { explorerItems.append(item) }
  explorerPreview=nil
  explorerStatus="Added to Selected recordings."
 }
 func previewExplorer(_ item:ExplorerItem){do{explorerPlayer?.stop();explorerPlayer=try AVAudioPlayer(contentsOf:item.url);explorerPlayer?.play();explorerStatus="Playing original · "+item.originalFilename}catch{explorerStatus="Unable to preview "+item.originalFilename}}
 func importExplorer(){guard !explorerItems.isEmpty else{return};var used=Set(library().dropFirst()),metadata=loadVoiceMetadata(),added=0,skipped=0
  for item in explorerItems where !item.duplicate {let base=clean(item.name).isEmpty ? String(item.originalFilename.dropLast(4)):clean(item.name);var id=String(base.prefix(100)),n=2;while used.contains(id){id=String(base.prefix(95))+" (\(n))";n+=1};do{try fm.copyItem(at:item.url,to:voices.appendingPathComponent(id+".wav"));used.insert(id);metadata[id]=VoiceMetadata(originalFilename:item.originalFilename,tags:item.tags,favorite:item.favorite,licenseNote:item.licenseNote);if item.name != id {voiceLabels[id]=item.name};added+=1}catch{skipped+=1}}
  saveVoiceMetadata(metadata);UserDefaults.standard.set(voiceLabels,forKey:"voiceLabels");names=library();explorerStatus="Imported \(added) voice"+(added==1 ? "":"s")+(skipped>0 ? " · \(skipped) skipped":"")
 }
 func generateExplorerTest(){let sentence=explorerTestText.trimmingCharacters(in:.whitespacesAndNewlines);guard !sentence.isEmpty,let item=explorerItems.first(where:{$0.duplicate==false}) else{return};guard let id=names.first(where:{labelFor($0)==item.name || $0==item.name}) else {explorerStatus="Import this voice before generating a test.";return};voice=id;showExplorer=false;generate(true,preview:sentence)}
 func record(){
  if let r=recording {r.stop();ref=r.url;recording=nil;message="Recording ready";return}
  AVCaptureDevice.requestAccess(for:.audio){ok in DispatchQueue.main.async{
   guard ok else {message="Allow microphone access in System Settings.";return}
   do {
    let r=try AVAudioRecorder(url:fm.temporaryDirectory.appendingPathComponent(UUID().uuidString+".wav"),settings:[AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:44100,AVNumberOfChannelsKey:1,AVLinearPCMBitDepthKey:16])
    if r.record(){clearMic();micFile=r.url;ref=nil;recording=r;message="Recording…"}else{message="Microphone unavailable"}
   }catch{message=error.localizedDescription}
  }}
 }
 @LocalState var voiceLabels=UserDefaults.standard.dictionary(forKey:"voiceLabels") as? [String:String] ?? [:]
 @LocalState var showRename=false
 @LocalState var renameID=""
 @LocalState var newLabel=""
 func labelFor(_ id:String)->String {voiceLabels[id] ?? id}
 func nameTaken(_ label:String,except id:String="")->Bool{
  names.contains{$0 != id && labelFor($0).caseInsensitiveCompare(label) == .orderedSame}
 }
 var trimmedLabel:String {newLabel.trimmingCharacters(in:.whitespacesAndNewlines)}
 var renameError:String {
  if trimmedLabel.isEmpty {return "Enter a voice name."}
  if trimmedLabel.count>100 {return "Use 100 characters or fewer."}
  if nameTaken(trimmedLabel,except:renameID){return "That voice name is already taken."}
  return ""
 }
 func saveLabel(){
  guard renameID != "Default voice",names.contains(renameID),renameError.isEmpty else{return}
  var updated=voiceLabels
  if trimmedLabel==renameID {updated.removeValue(forKey:renameID)}else{updated[renameID]=trimmedLabel}
  UserDefaults.standard.set(updated,forKey:"voiceLabels")
  voiceLabels=updated
  status="Renamed to "+trimmedLabel+(voice==renameID ? "" : " · Narrator unchanged")
  showRename=false
 }
 @LocalState var showTrash=false
 @LocalState var trashID=""
 @LocalState var fallback="Default voice"
 @LocalState var affected:VoiceImpact?
 @LocalState var problem=""
 func inspectVoice(_ id:String){
  trashID=id;fallback=voice==id ? "Default voice":voice
  affected=nil;problem=""
  do{affected=try VoiceImpact(id)}catch{problem=error.localizedDescription}
 }
 func removeVoice(){
  guard let prior=affected,prior.id==trashID else{return}
  do{
   let plan=try VoiceImpact(trashID)
   guard prior.roles==plan.roles && prior.presetNames==plan.presetNames else {inspectVoice(trashID);problem="Assignments changed. Review them again.";return}
   let title=labelFor(trashID)
   try plan.remove(replacement:fallback)
   if voice==trashID {voice=fallback}
   cast.lineVoices=cast.lineVoices?.mapValues{$0==trashID ? fallback:$0}
   cast.voices=cast.voices.mapValues{$0==trashID ? fallback:$0}
   voiceLabels.removeValue(forKey:trashID)
   UserDefaults.standard.set(voiceLabels,forKey:"voiceLabels")
   names=library();showTrash=false;status="Moved "+title+" to Trash"
  }catch{problem=error.localizedDescription}
 }
 var trashPanel:some View{
  VStack(alignment:.leading,spacing:14){
   Text("Move Voice to Trash").font(.title2.bold())
   Picker("Recording",selection:Binding(get:{trashID},set:{inspectVoice($0)})){
    ForEach(Array(names.dropFirst()),id:\.self){Text(labelFor($0)).tag($0)}
   }
   if let plan=affected{
    let used = !plan.roles.isEmpty || !plan.presetNames.isEmpty || trashID==voice
    if used {
     Label("This voice is in use",systemImage:"exclamationmark.triangle").font(.headline)
     if trashID==voice {Text("Current narrator")}
     if !plan.presetNames.isEmpty {Text("Presets • "+plan.presetNames.joined(separator:", ")).lineLimit(3)}
     if !plan.roles.isEmpty {Text("Cast • "+plan.roles.joined(separator:", ")).lineLimit(3)}
     Picker("Replace with",selection:$fallback){
      ForEach(names.filter{$0 != trashID},id:\.self){Text(labelFor($0)).tag($0)}
     }
    }
    Text("Only the voice recording moves to the Mac’s Trash. Saved narrations stay unchanged.").fixedSize(horizontal:false,vertical:true)
   }
   if !problem.isEmpty{Text(problem)}
   HStack{Spacer();Button("Cancel"){showTrash=false}.keyboardShortcut(.cancelAction)
    Button("Move to Trash",role:.destructive){removeVoice()}.disabled(affected==nil || fallback==trashID)}
  }.padding(24).frame(width:475)
 }
 var remoteExplorerList:some View {
  Group {
   if !remoteVoices.isEmpty {
    TextField("Filter donated voices",text:$remoteSearch)
    ScrollView {VStack(alignment:.leading,spacing:5) {
     ForEach(remoteVoices.filter{remoteSearch.isEmpty || $0.path.localizedCaseInsensitiveContains(remoteSearch)}) { r in
      HStack {Text(r.filename).lineLimit(1);Spacer();Text(r.size.map{"\($0/1024) KB"} ?? "").foregroundStyle(.secondary);Button("Preview sample"){stageRemote(r)}}
     }
    }}.frame(maxHeight:150)
    Text("Only WAV files are listed. Enhanced WAVs appear first. Safetensors are ignored.").font(.caption).foregroundStyle(.secondary)
   }
  }
 }
 var selectedExplorerList:some View {
  Group {
   if !explorerItems.isEmpty {
    Divider();Text("Selected recordings").font(.headline)
    ScrollView {VStack(alignment:.leading,spacing:9) {
     ForEach($explorerItems) { $item in
      VStack(alignment:.leading,spacing:5) {
       HStack {Button("Play original"){previewExplorer(item)};Text(item.originalFilename).font(.caption).lineLimit(1);Spacer();if item.duplicate {Label("Duplicate",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)}}
       TextField("Voice name",text:$item.name)
       TextField("Tags, such as warm or dramatic",text:$item.tags)
       TextField("License or source note",text:$item.licenseNote)
       Toggle("Favorite",isOn:$item.favorite).toggleStyle(.checkbox)
      }.padding(8).background(.quaternary.opacity(0.35)).clipShape(RoundedRectangle(cornerRadius:8))
     }
    }}.frame(maxHeight:240)
    HStack {TextField("Optional test sentence",text:$explorerTestText);Button("Generate Test Sentence"){generateExplorerTest()}.disabled(explorerTestText.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || busy)}
    Text("Test generation is optional and runs only when you click the button.").font(.caption).foregroundStyle(.secondary)
   }
  }
 }
 var explorerPreviewCard:some View {
  Group {
   if let item=explorerPreview {
    VStack(alignment:.leading,spacing:6) {
     Text("Preview sample").font(.headline)
     HStack {Button("Play original"){previewExplorer(item)};Text(item.originalFilename).font(.caption).lineLimit(1);Spacer();Button("Add to Selected"){addExplorerPreview()};Button("Remove"){explorerPlayer?.stop();explorerPlayer=nil;try? fm.removeItem(at:item.url);explorerPreview=nil;explorerStatus="Preview removed."}}
    }.padding(8).background(.quaternary.opacity(0.35)).clipShape(RoundedRectangle(cornerRadius:8))
   }
  }
 }
 var explorerPanel:some View {
  VStack(alignment:.leading,spacing:12) {
   HStack {Text("Voice Explorer").font(.title.bold());Spacer();Button("Done"){explorerPlayer?.stop();explorerPlayer=nil;showExplorer=false}.keyboardShortcut(.cancelAction)}
   Text("Import WAV recordings, preview originals, and edit names, tags, favorites, and source notes before adding them to your library.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
   HStack {Button("Choose WAVs or Folder…"){chooseExplorerFiles()};Button(remoteLoading ? "Loading…":"Browse Kyutai Voice Donations"){if remoteVoices.isEmpty{loadRemoteVoices()}else{remoteVoices=[]}}.disabled(remoteLoading)}
   remoteExplorerList
   explorerPreviewCard
   selectedExplorerList
   Text(explorerStatus).font(.caption).foregroundStyle(.secondary)
   HStack {Spacer();Button("Import Selected to Voice Library"){importExplorer()}.buttonStyle(.borderedProminent).disabled(explorerItems.isEmpty || explorerItems.allSatisfy{$0.duplicate})}
  }.padding(20).frame(width:650,height:620)
 }

 var libraryButtons:some View{
  VStack(alignment:.leading,spacing:6){
   HStack{Button("Add Voice…"){message="";showLibrary=true};Button("Voice Explorer…"){explorerPlayer?.stop();explorerPlayer=nil;if let old=explorerPreview{try? fm.removeItem(at:old.url)};explorerPreview=nil;explorerItems=[];remoteVoices=[];remoteSearch="";explorerStatus="Choose local WAVs or browse Kyutai samples.";showExplorer=true}}
   HStack{Button("Rename…"){names=library();guard names.count>1 else{return};renameID="";newLabel="";showRename=true}.disabled(names.count<2);Button("Move to Trash…"){names=library();guard names.count>1 else{return};trashID="";affected=nil;showTrash=true}.disabled(names.count<2)}
  }.controlSize(.small)
 }
 var renamePanel:some View{
  VStack(alignment:.leading,spacing:16){
   Text("Rename Voice").font(.title2.bold())
   Picker("Voice",selection:Binding(get:{renameID},set:{renameID=$0;newLabel=labelFor($0)})){
    ForEach(Array(names.dropFirst()),id:\.self){Text(labelFor($0)).tag($0)}
   }
   TextField("New voice name",text:$newLabel).textFieldStyle(.roundedBorder)
   if !renameError.isEmpty {Label(renameError,systemImage:"exclamationmark.triangle")}
   else{Text("This updates the name throughout Chatter Studio. The recording, presets and cast assignments stay connected.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
   HStack{
    if voiceLabels[renameID] != nil {Button("Use Original Name"){newLabel=renameID}}
    Spacer()
    Button("Cancel"){showRename=false}.keyboardShortcut(.cancelAction)
    Button("Rename"){saveLabel()}.keyboardShortcut(.defaultAction).disabled(!renameError.isEmpty || trimmedLabel==labelFor(renameID))
   }
  }.padding(24).frame(width:450)
 }

 func importVoice(){
  guard let input=ref else{return}
  let base=name.trimmingCharacters(in:.whitespacesAndNewlines)
  guard !base.isEmpty,base.count<=100,base.caseInsensitiveCompare("Default voice") != .orderedSame else {message="Choose a name of up to 100 characters.";return}
  names=library()
  var title=base
  var old:String?
  if let match=names.dropFirst().first(where:{labelFor($0).caseInsensitiveCompare(base) == .orderedSame}){
   let alert=NSAlert()
   alert.messageText="A voice named “"+labelFor(match)+"” already exists."
   alert.informativeText="Keep Both gives the new voice a number. Replace moves the previous recording to Trash and uses the new recording for every preset and character linked to that voice."
   alert.addButton(withTitle:"Keep Both")
   alert.addButton(withTitle:"Cancel")
   alert.addButton(withTitle:"Replace").hasDestructiveAction=true
   switch alert.runModal(){
   case .alertFirstButtonReturn:
    var n=2
    repeat {title=String(base.prefix(94))+" (\(n))";n+=1}while nameTaken(title)
   case .alertThirdButtonReturn:old=match;title=labelFor(match)
   default:return
   }
  }
  do{
   let tmp=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString+".wav")
   defer{try? fm.removeItem(at:tmp)}
   let p=Process();p.executableURL=URL(fileURLWithPath:"/usr/bin/afconvert")
   p.arguments=["-f","WAVE","-d","LEI16",input.path,tmp.path];try p.run();p.waitUntilExit()
   guard p.terminationStatus==0 else {message="Unable to convert this recording.";return}
   let sound=try AVAudioFile(forReading:tmp)
   guard sound.length>0 else {message="The recording is empty.";return}
   let id=try installVoice(tmp,title,replacing:old)
   voiceLabels[id]=id==title ? nil:title
   UserDefaults.standard.set(voiceLabels,forKey:"voiceLabels")
   names=library();voice=id;ref=nil;name="";showLibrary=false;status=(old==nil ? "Added ":"Replaced ")+title
  }catch{message=error.localizedDescription}
 }
 var libraryPanel:some View {
  VStack(alignment:.leading,spacing:16){
   Text("Add a narrator").font(.title.bold())
   Text("Use your own voice or a recording you have permission to use.")
   TextField("Narrator name",text:$name)
   HStack{
    Button("Choose Audio…"){let open=NSOpenPanel();open.allowedContentTypes=[.audio];if open.runModal() == .OK {clearMic();ref=open.url;message=""}}.disabled(recording != nil)
    Button(recording == nil ? "Record Microphone" : "Stop Recording"){record()}
   }
   Text(ref?.lastPathComponent ?? "No recording selected").foregroundStyle(.secondary)
   Text(message)
   HStack{Spacer();Button("Cancel"){recording?.stop();recording=nil;ref=nil;showLibrary=false}
    Button("Save to Voice Library"){importVoice()}.disabled(ref==nil || recording != nil || name.isEmpty).buttonStyle(.borderedProminent)}
  }.padding(26).frame(width:460).interactiveDismissDisabled()
 }
 func setPreset(_ key:String){
  guard let a=try? presets()[key],a.count==9,let v=a.first as? String,names.contains(v),let d=Array(a.dropFirst()) as? [Double] else {status="Preset or narrator unavailable";return}
  values=d;advanced=advancedValues("advancedPreset."+key);voice=v;preset=key;status="Loaded "+key
  if UserDefaults.standard.array(forKey:"pauseExtraPreset."+key) != nil {pauseExtra=pauseExtraValues("pauseExtraPreset."+key)}
 }
 func addPreset(){
  do{
   var p=try presets()
   let k=preset.trimmingCharacters(in:.whitespacesAndNewlines)
   guard !k.isEmpty else {status="Enter a preset name";return}
   let replacing = p[k] != nil
   p[k]=[voice as Any]+values.map{$0 as Any}
   try JSONSerialization.data(withJSONObject:p).write(to:presetURL,options:.atomic)
   UserDefaults.standard.set(advanced,forKey:"advancedPreset."+k)
   UserDefaults.standard.set(pauseExtra,forKey:"pauseExtraPreset."+k)
   choices=p.keys.sorted();preset=k;status=(replacing ? "Updated " : "Saved ")+k
  }catch{status=error.localizedDescription}
 }
 var advancedPanel:some View{
  DisclosureGroup(isExpanded:$expanded){
   VStack(alignment:.leading,spacing:12){
    ForEach(advancedControls.indices,id:\.self){i in
     let c=advancedControls[i]
     VStack(alignment:.leading,spacing:3){
      HStack{Text(c.0);Spacer();Text(String(format:"%.2f",advanced[i])).bold().monospacedDigit()}
      Slider(value:$advanced[i],in:c.1...c.2,step:c.3).accessibilityLabel(c.0)
      Text(c.4).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
     }
    }
    Button("Reset Advanced"){advanced=advancedDefaults}.disabled(advanced==advancedDefaults)
   }.padding(.top,8)
  }label:{Text("Advanced").font(.headline)}
 }
 var controls:some View{
  ScrollView{
   VStack(alignment:.leading,spacing:12){
    Text("Narrator").font(.headline)
    libraryButtons
    Picker("Voice",selection:$voice){ForEach(names,id:\.self){Text(labelFor($0)).tag($0)}}.labelsHidden().id(voiceLabels).frame(maxWidth:.infinity)
    ForEach(knobs.indices,id:\.self){i in
     let k=knobs[i]
     if i==1 || i==4 || i==5 {Divider();Text(["Voice settings","Speaking pace","Extra pauses"][i==1 ? 0 : i==4 ? 1 : 2]).font(.headline)}
     if i != 0 {VStack(spacing:2){
      HStack{Text(k.0);Spacer();Text(i>=5 ? "\(Int(values[i])) ms":String(format:"%.2f",values[i])).monospacedDigit().bold()}
      Slider(value:$values[i],in:k.1...k.2,step:k.3).accessibilityLabel(k.0)}
     }
    }
    ForEach(pauseExtraControls.indices,id:\.self){i in
     let c=pauseExtraControls[i]
     VStack(spacing:2){
      HStack{Text(c.0);Spacer();Text("\(Int(pauseExtra[i])) ms").monospacedDigit().bold()}
      Slider(value:$pauseExtra[i],in:c.1...c.2,step:c.3).accessibilityLabel(c.0+" pause")
     }
    }
    Text("Scene break, chapter and chapter title pauses use the breaks found when you imported the manuscript. The chapter title pause comes after the heading line. Where several pauses meet, only the longest is used.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    Divider()
    advancedPanel
    Divider()
    Label("Settings saved automatically",systemImage:"checkmark.circle").font(.caption).foregroundStyle(.secondary)
    HStack{Menu("Load Preset"){ForEach(choices,id:\.self){key in Button(key){setPreset(key)}}}.disabled(choices.isEmpty);Button("Reset Settings"){values=defaults;advanced=advancedDefaults;pauseExtra=pauseExtraDefaults}}
    HStack{TextField("Preset name",text:$preset);Button("Save Preset"){addPreset()}}
   }.padding(20)
  }.frame(width:385).background(.regularMaterial)
 }
 var editor:some View{
  VStack(alignment:.leading,spacing:15){
   Label("Chatter Studio",systemImage:"waveform").font(.largeTitle.bold())
   HStack{Text("Manuscript").font(.headline);Button("Import Word…"){chooseDocument()}.keyboardShortcut("o").disabled(busy)
    Button("Cast",systemImage:"person.2"){scan();castOpen=true}.disabled(busy || installing)
    Button(chaptersStale ? "Chapters (check)…" : "Chapters…"){showChapters=true}.disabled(busy || text.isEmpty)
    Button("Pronunciation…"){refreshPron();showPron=true}.disabled(busy)
    Button("Project…"){refreshProject();showProject=true}
    if let old=priorText {Button("Undo Import"){activeQuote=nil;selectedPassage="";text=old;priorText=nil
     if let p=priorImport {chapters=p.chapters;chapterKey=p.textKey;importBlocks=p.blocks;importName=p.sourceName;importScenes=p.sceneBreaks ?? []}
     priorImport=nil;chaptersStale = !chapters.isEmpty && castKey(old) != chapterKey;status="Previous text restored"}.disabled(busy)}
    Spacer();Text("\(text.split(whereSeparator:{$0.isWhitespace}).count) words").foregroundStyle(.secondary)}
   if !dialogue.isEmpty {reviewBar}
   ManuscriptView(text:$text,excerpt:$selectedPassage,current:$activeQuote,marks:markers,jump:jump,reveal:reveal,menu:speakerMenu).clipShape(RoundedRectangle(cornerRadius:10)).overlay(RoundedRectangle(cornerRadius:10).stroke(.quaternary))
   HStack{
    let excerpt=selectedPassage
    Button("Preview Selection",systemImage:"waveform"){previewSelection()}.disabled(excerpt.isEmpty || busy || !ready).keyboardShortcut("p",modifiers:[.command,.shift])
    Text(excerpt.isEmpty ? "Highlight text above to try a reading." : "\(excerpt.split(whereSeparator:{$0.isWhitespace}).count) words selected").font(.callout).foregroundStyle(.secondary)
    Spacer()
   }
   if !dialogue.isEmpty && !castID.isEmpty {Toggle("Use cast for full narration",isOn:$castEnabled).disabled(busy)}
   if !ready {
    Text("Install the local speech engine on this Apple Silicon Mac. Setup and first use download Python, speech packages and model files. Allow several GB of free space.").font(.callout)
    Button("Set Up ChatterStudio"){setup()}.disabled(installing)
   }
   HStack{if busy || installing {ProgressView().controlSize(.small)};Text(status).lineLimit(3).textSelection(.enabled);Spacer()
    if busy {Button(action:stop){Label(stopping ? "Stopping…" : "Stop",systemImage:"stop.fill")}.keyboardShortcut(.cancelAction).controlSize(.large).buttonStyle(.borderedProminent).tint(.red).disabled(stopping)}
    else if ready {
    Button("Audition Voice"){generate(true)}.disabled(busy)
    Button(castEnabled ? "Generate Cast":"Generate Narration"){if castEnabled {runCast(false)} else {generate()}}.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.return,modifiers:.command).disabled(busy || text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}}
   DisclosureGroup("Performance",isExpanded:$performanceOpen){PerformancePanel(metrics:performance,appCPU:appCPU,appMemory:appMemory,pressure:memoryPressure)}
   Divider()
   HStack{
    Button(playing ? "Pause":"Play",systemImage:playing ? "pause.fill":"play.fill"){
     if playing {audio?.pause()}else{audio?.currentTime=position;audio?.play()};playing.toggle()
    }
    Slider(value:Binding(get:{position},set:{position=$0;audio?.currentTime=$0}),in:0...max(audio?.duration ?? 1,0.01))
    Text(String(format:"%.1f / %.1f s",position,audio?.duration ?? 0)).monospacedDigit()
   }.disabled(audio==nil || busy)
   if isSample && chapterData != nil {Button("Return to Narration"){restoreChapter()}.disabled(busy)}
   HStack{TextField("Recording filename",text:$filename);Button("Save Recording"){store()}.disabled(take==nil || busy);Button("Saved Folder"){NSWorkspace.shared.open(saved)}}
  }.padding(24)
 }
 var body:some View{
  Group{if castOpen {castWorkspace}else{HStack(spacing:0){editor;Divider();controls.disabled(busy)}}}.frame(minWidth:875,minHeight:625)
   .sheet(isPresented:$showTrash){trashPanel.onAppear{
    let current=library()
    names=current
    if let first=current.dropFirst().first {inspectVoice(voice != "Default voice" && current.contains(voice) ? voice:first)}
   }}
   .sheet(isPresented:$showRename){renamePanel.onAppear{
    let current=library()
    names=current
    if let first=current.dropFirst().first {
     renameID=voice != "Default voice" && current.contains(voice) ? voice:first
     newLabel=labelFor(renameID)
    }
   }}
   .sheet(isPresented:$showLibrary,onDismiss:{clearMic()}){libraryPanel}
   .sheet(isPresented:$showChapters){chapterPanel}
   .sheet(isPresented:$showPron){pronPanel}
   .sheet(isPresented:$showProject){projectPanel}
   .sheet(isPresented:$showExplorer,onDismiss:{explorerPlayer?.stop()}){explorerPanel}
   .onAppear{
    do{for u in [voices,saved]{try fm.createDirectory(at:u,withIntermediateDirectories:true)}}catch{status=error.localizedDescription}
    if !names.contains(voice){voice="Default voice"}
    pronBook=loadPronunciation()
    if let r=loadImportRecord(),!text.isEmpty,r.textKey==castKey(text) {
     chapters=r.chapters;chapterKey=r.textKey;importBlocks=r.blocks;importName=r.sourceName;importScenes=r.sceneBreaks ?? []
    }
    startupProject()
   }
   .onChange(of:cast){old,new in persist(new);if old.overrides != new.overrides && !castID.isEmpty {dialogue=scanDialogue(text,new)};scheduleAutosave()}
   .onChange(of:text){_,_ in activeQuote=nil;selectedPassage="";castID="";castEnabled=false;dialogue=[];scheduleAutosave()}
   .onChange(of:text){_,new in if !chapters.isEmpty && castKey(new) != chapterKey {chaptersStale=true}}
   .onChange(of:chapters){_,_ in if !chaptersStale && !importName.isEmpty {saveImportRecord(chapterRecord())}}
   .onChange(of:pronBook){_,_ in savePronunciation(pronBook);if showPron && pronTab==0{refreshPron()}}
   .onChange(of:pronTab){_,t in if t==0{refreshPron()}}
   .task(id:text){
    if !text.isEmpty && castID.isEmpty {
     do{try await Task.sleep(nanoseconds:300_000_000)}catch{return}
     if !Task.isCancelled && castID.isEmpty {scan(automatic:true)}
    }
   }
   .onChange(of:advanced){_,new in UserDefaults.standard.set(new,forKey:"advancedValues");scheduleAutosave()}
   .onChange(of:pauseExtra){_,new in UserDefaults.standard.set(new,forKey:"pauseExtra");scheduleAutosave()}
   .onChange(of:quality){_,new in qualitySave(new);audioPlan=nil;scheduleAutosave()}
   .onChange(of:values){_,new in UserDefaults.standard.set(new,forKey:"lastControls");scheduleAutosave()}
   .onChange(of:voice){_,_ in scheduleAutosave()}
   .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)){_ in stop();saveProjectNow()}
   .onReceive(NotificationCenter.default.publisher(for:NSApplication.didResignActiveNotification)){_ in saveProjectNow()}
   .onDisappear{saveProjectNow()}
   .onReceive(timer){_ in if playing,let a=audio {position=a.currentTime;if !a.isPlaying {playing=false;position=0}}}
   .onReceive(performanceTimer){_ in if performanceOpen {refreshPerformance()}}
 }
}
