#!/usr/bin/env python3
"""Compiles the real Latch/EmailInvites.swift and checks when an invitation
code is emailed: at once, never twice at the same time, again with growing gaps
after a failure, at most five automatic failures, and "Resend code" always.
Then checks the wiring: adding a contact sends now, and a code is marked as sent
only after the server accepted it. No iOS build, network or saved state.
"""
from pathlib import Path
import subprocess
import sys
import tempfile
sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / 'Latch/EmailInvites.swift').read_text()
main = r'''
import Foundation
func check(_ ok: Bool, _ what: String) { guard ok else { fatalError(what) } }
var a = EmailInviteAttempts()
check(a.status["x"] == nil, "nothing yet")
check(!a.begin("", automatic: true, uptime: 0), "no invitation id")
check(a.begin("x", automatic: true, uptime: 0), "first try is immediate")
check(a.status["x"] == .sending, "sending")
check(!a.begin("x", automatic: true, uptime: 0), "not twice")
check(!a.begin("x", automatic: false, uptime: 0), "not twice by hand")
check(a.begin("y", automatic: true, uptime: 0), "others are independent")
a.failed("x", .couldNotSend, uptime: 10)
check(a.status["x"] == .failed(.couldNotSend), "failure is shown")
check(!a.begin("x", automatic: true, uptime: 39), "waits 30 s")
check(a.begin("x", automatic: true, uptime: 40), "then tries again")
a.failed("x", .couldNotSend, uptime: 40)
check(!a.begin("x", automatic: true, uptime: 99), "gap grows")
check(a.begin("x", automatic: false, uptime: 41), "by hand ignores the gap")
a.failed("x", .dailyLimit, uptime: 41)
check(!a.begin("x", automatic: true, uptime: 3000), "a limit waits an hour")
check(a.begin("x", automatic: true, uptime: 3641), "an hour later")
a.failed("x", .couldNotSend, uptime: 3641)
check(a.begin("x", automatic: true, uptime: 1e6), "fifth")
a.failed("x", .couldNotSend, uptime: 1e6)
check(!a.begin("x", automatic: true, uptime: 1e9), "automatic tries stop")
check(a.begin("x", automatic: false, uptime: 1e9), "by hand still works")
a.succeeded("x")
check(a.status["x"] == .sent, "sent")
check(EmailInviteAttempts.gap(after: 50, .couldNotSend) == 900, "gap is capped")
check(EmailInviteFailure.forConnection(URLError(.timedOut)) == .mayHaveArrived, "timeout")
check(EmailInviteFailure.forConnection(URLError(.networkConnectionLost)) == .mayHaveArrived, "dropped")
check(EmailInviteFailure.forConnection(URLError(.notConnectedToInternet)) == .couldNotSend, "offline")
check(EmailInviteFailure.forConnection(URLError(.badServerResponse)) == .couldNotSend, "refused by the server")
check(a.begin("z", automatic: true, uptime: 0), "z")
a.failed("z", .mayHaveArrived, uptime: 0)
check(!a.begin("z", automatic: true, uptime: 1e12), "never sent twice by itself")
check(a.begin("z", automatic: false, uptime: 1), "by hand it can")
print("ok")
'''
with tempfile.TemporaryDirectory() as folder:
    f = Path(folder)
    (f / 'EmailInvites.swift').write_text(source)
    (f / 'main.swift').write_text(main)
    subprocess.run(['xcrun', 'swiftc', str(f / 'EmailInvites.swift'), str(f / 'main.swift'), '-o', str(f / 't')], check=True)
    assert subprocess.run([str(f / 't')], check=True, capture_output=True, text=True).stdout == 'ok\n'


def declaration(text, signature):
    start = text.index(signature)
    end = text.index('{', start) + 1
    depth = 1
    while depth:
        depth += (text[end] == '{') - (text[end] == '}')
        end += 1
    return text[start:end]


app = (ROOT / 'Latch/AppModel.swift').read_text()
assert 'if case .addContact = action { sendPendingEmailInvites() }' in declaration(app, 'func queue(_ action: ChangeAction)')
send = declaration(app, 'func sendEmailInvite(')
assert send.index('try await EmailCodeService.sendInviteCode(') < send.index('ContactsRelay.markSent('), 'marked only once sent'
assert app.count('EmailCodeService.sendInviteCode(') == 1, 'one path'
assert 'if failure == .mayHaveArrived {' in send and send.count('ContactsRelay.markSent(') == 2, 'maybe sent: no second email by itself'
assert 'beginBackgroundTask' in send and 'defer { finishBackground() }' in send
page = (ROOT / 'Latch/SkipWayEditors.swift').read_text()
assert 'EmailCodeService.sendInviteCode(' not in page and 'model.sendEmailInvite(contact, automatic: false)' in page
assert 'if inviteSent || sending {' in page, 'the code box is there while it sends'
print('email invites: ok')
