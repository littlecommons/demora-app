#!/usr/bin/env python3
"""When a trusted contact can be asked (docs/release-2.2.0.md §2). Compiles the
real SharedModels.swift and checks: "not in / not at" passes only on a clear
answer (never off, vague, simulated, near a border or at sea); what counts as
stricter; that a request's proof covers exactly the conditions it passed, for an
hour, unchanged; and that old contacts stay "anytime" while unreadable
conditions mean never. Then source guards: one location read on Send, nothing
kept, both approval paths carry the proof, and the change can't be skipped.
No iOS build, network, saved state or real location.
"""
from pathlib import Path
import subprocess
import sys
import tempfile
sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[1]


def declaration(source, signature):
    start = source.index(signature)
    end = source.index('{', start) + 1
    depth = 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end]


models = (ROOT / 'Shared/SharedModels.swift').read_text()
models = models.replace('import FamilyControls\n', '').replace('import ManagedSettings\n', '')
phrases = declaration((ROOT / 'Shared/PhraseWords.swift').read_text(), 'enum PhraseWords {')
stubs = r'''
import Foundation
struct FamilyActivitySelection: Codable, Equatable {
    var includeEntireCategory = false
    var applicationTokens: Set<String> = []
    var categoryTokens: Set<String> = []
    var webDomainTokens: Set<String> = []
}
func tr(_ text: String) -> String { text }
enum TimeGuard { static func now() -> Date { fatalError("models must not read the clock") } }
'''
driver = r'''
var count = 0
func check(_ ok: Bool, _ what: String) { count += 1; if !ok { print("FAIL: " + what); exit(1) } }
let now = Date(timeIntervalSince1970: 1_800_000_000)
var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
let clock = ConditionalClockInput(guardedNow: now, wallNow: now, calendar: utc, recentTimeZoneIDs: [])
func fix(_ lat: Double, _ lon: Double, code: String?, border: Double, accuracy: Double = 20, precise: Bool = true,
         simulated: Bool = false, age: Double = 1) -> ConditionalLocationInput {
    .fix(ConditionalLocationFix(latitude: lat, longitude: lon, horizontalAccuracy: accuracy, age: age,
                                isPrecise: precise, isSimulated: simulated, isFromAccessory: false),
         country: ConditionalCountryLookup(regionCode: code, borderDistanceMeters: border))
}
func status(_ c: ContactCondition, _ l: ConditionalLocationInput) -> ConditionStatus {
    ConditionEvaluator.contactResult(c, clock: clock, location: l).status
}
let notMexico = ContactCondition(condition: .country("MX"), negated: true)
let inMexico = ContactCondition(condition: .country("MX"))
check(status(notMexico, fix(40.4, -3.7, code: "ES", border: 300_000)) == .met, "Madrid is not Mexico")
check(status(notMexico, fix(19.4, -99.1, code: "MX", border: 300_000)) == .notMet, "Mexico City is Mexico")
check(status(inMexico, fix(19.4, -99.1, code: "MX", border: 300_000)) == .met, "in Mexico")
check(status(notMexico, fix(32.55, -117.03, code: "US", border: 1500)) == .unknown, "next to the border: can't tell")
check(status(notMexico, fix(32.8, -117.1, code: "US", border: 9000, accuracy: 10_000, precise: false)) == .unknown, "vague near it")
check(status(notMexico, fix(21, -88, code: nil, border: 50_000)) == .unknown, "at sea: can't tell")
check(status(notMexico, fix(40.4, -3.7, code: "ES", border: 300_000, simulated: true)) == .unknown, "simulated")
check(status(notMexico, fix(40.4, -3.7, code: "ES", border: 300_000, age: 60)) == .unknown, "old fix")
check(status(notMexico, .unavailable(.locationOff)) == .unknown, "location off is not a way around")
check(status(notMexico, .notRead) == .unknown, "not read")
let home = ConditionalPlace(name: "Home", latitude: 40.4168, longitude: -3.7038, radiusMeters: 25_000)
let notHome = ContactCondition(condition: .place(home), negated: true)
check(status(notHome, fix(40.4168, -3.7038, code: "ES", border: 300_000)) == .notMet, "at home")
check(status(notHome, fix(41.4, -3.7, code: "ES", border: 300_000)) == .met, "far from home")
check(status(notHome, fix(40.6415, -3.7038, code: "ES", border: 300_000, accuracy: 100)) == .unknown, "on its edge")
check(status(notHome, fix(41.4, -3.7, code: "ES", border: 300_000, precise: false)) == .unknown, "a place needs precise")
let weekday = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: now).weekday!
check(status(ContactCondition(condition: .days([weekday])), .notRead) == .met, "days need no location")
check(status(ContactCondition(condition: .days([weekday % 7 + 1])), .notRead) == .notMet, "another day")
let off = ConditionalClockInput(guardedNow: now, wallNow: now.addingTimeInterval(4000), calendar: utc, recentTimeZoneIDs: [])
check(ConditionEvaluator.contactResult(ContactCondition(condition: .days([weekday])), clock: off, location: .notRead).status
      == .unknown, "changed clock")
let badNot = ContactCondition(condition: .days([1]), negated: true)
check(!badNot.isValid && status(badNot, .notRead) == .unknown, "not only for places and countries")
check(!ContactCondition.areValid([.unreadable]) && status(.unreadable, fix(40, -3, code: "ES", border: 1e6)) == .unknown, "unreadable never passes")
check(!ContactCondition.areValid(Array(repeating: inMexico, count: 5)), "up to four")

let days = ContactCondition(condition: .days([2, 3]))
check(ContactCondition.isStricter([notMexico], than: []), "first condition: stricter")
check(ContactCondition.isStricter([days, notMexico], than: [notMexico]), "one more: stricter, any order")
check(!ContactCondition.isStricter([], than: [notMexico]), "anytime again: looser")
check(!ContactCondition.isStricter([days], than: [notMexico]), "replaced: looser")
check(!ContactCondition.isStricter([inMexico], than: [notMexico]), "flipped: looser")

var mom = TrustedContact(name: "Mom", kind: .email("m@example.com"))
check(ContactConditionChecks.none.allows(mom, now: now), "anytime needs no proof")
mom.approvalConditions = [notMexico]
check(!ContactConditionChecks.none.allows(mom, now: now), "a request without proof doesn't count")
let proof = ContactConditionChecks(passed: [mom.id: [notMexico]], checkedAt: now)
check(proof.allows(mom, now: now) && proof.allows(mom, now: now.addingTimeInterval(3599)), "for an hour")
check(!proof.allows(mom, now: now.addingTimeInterval(3600)), "then it expires")
check(!proof.allows(mom, now: now.addingTimeInterval(-3600)), "a clock far behind")
check(!ContactConditionChecks(passed: [UUID(): [notMexico]], checkedAt: now).allows(mom, now: now), "someone else's proof")
mom.approvalConditions = [notMexico, days]
check(!proof.allows(mom, now: now), "conditions changed since")
var broken = mom; broken.approvalConditions = [.unreadable]
check(!ContactConditionChecks(passed: [broken.id: [.unreadable]], checkedAt: now).allows(broken, now: now), "unreadable never counts")
let coded = try! JSONDecoder().decode(ContactConditionChecks.self, from: JSONEncoder().encode(proof))
check(coded == proof, "proof survives saving")
check(!String(data: try! JSONEncoder().encode(proof), encoding: .utf8)!.contains("latitude"), "no location in it")

func object(_ c: TrustedContact) -> [String: Any] {
    try! JSONSerialization.jsonObject(with: JSONEncoder().encode(c)) as! [String: Any]
}
func decode(_ o: [String: Any]) -> TrustedContact {
    try! JSONDecoder().decode(TrustedContact.self, from: JSONSerialization.data(withJSONObject: o))
}
check(decode(object(mom)) == mom, "round trip")
var old = object(mom); old["approvalConditions"] = nil
check(decode(old).approvalConditions.isEmpty, "saved before 2.2.0: anytime")
var damaged = object(mom); damaged["approvalConditions"] = [["nonsense": 1]]
check(decode(damaged).approvalConditions == [.unreadable], "damaged: never, and the rest still loads")
print("contact conditions: \(count) checks passed")
'''
with tempfile.TemporaryDirectory() as folder:
    f = Path(folder)
    (f / 'main.swift').write_text(stubs + models + phrases + driver)
    subprocess.run(['xcrun', 'swiftc', str(f / 'main.swift'), '-o', str(f / 't')], check=True)
    run = subprocess.run([str(f / 't')], capture_output=True, text=True)
    print(run.stdout, end='')
    assert run.returncode == 0

engine = (ROOT / 'Shared/ChangeEngine.swift').read_text()
permitted = declaration(engine, 'private static func contactPermitted(')
assert permitted.count('checks.allows(contact, now: now)') == 2 and permitted.count('TimeGuard.now()') == 2, 'both paths'
capability = declaration(engine, 'static func overrideCapability(for action: ChangeAction)')
assert '.setContactConditions:\n            return nil' in capability, 'nobody can skip it'
service = (ROOT / 'Latch/ContactsService.swift').read_text()
assert service.count('checks: request.checks ?? .none') == 4, 'every approval carries what was checked'
sheet = (ROOT / 'Latch/SkipWaitSheet.swift').read_text()
step = declaration(sheet, 'private struct ContactRequestStep: View')
send = declaration(step, 'private func send() async')
assert send.index('await checkConditions(of: selectedContacts) else { return }') < send.index('EmailCodeService.requestCode(') \
    < send.index('ContactsRelay.sendRequests('), 'checked before anything is sent'
assert send.count('checks.allows($0.0, now: TimeGuard.now())') == 2, 'fresh contacts must still match'
assert step.count('locator.requestPermission()') == 1 and 'locator.requestPermission()' in declaration(step, 'private func allowLocation()')
assert 'locator.stop()' in step.split('.onDisappear {', 1)[1].split('}', 1)[0]
for line in step.splitlines():
    if '@State' in line:
        assert not any(w in line for w in ('LocationInput', 'LocationReadOutcome', 'latitude')), ('no fix kept', line)
print('contact conditions: source guards passed')
