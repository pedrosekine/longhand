"""A notification from Longhand itself, through macOS's notification centre
(UNUserNotificationCenter), as `notify-send` gives one on Omarchy.

Only a process with a bundle of its own has a centre: Longhand.app, whose
executable is its own copy of Python (macos/shortcuts.py). There the
notification carries Longhand's name and icon, sits under Longhand in System
Settings → Notifications, and a click on it opens today's note. Run any
other way (the venv's Python from a terminal), `available()` is False and the
caller says it by osascript instead (macos/notify.py), which macOS shows as
Script Editor's.

macOS asks the person once whether Longhand may send notifications
(`authorize`, at start). Until they have answered, `post` hands over to
`otherwise`: the caller says it as before. Once they have said no, `refused`
instead: no banner comes from elsewhere (Script Editor's, by osascript) in
Longhand's place, only the bell, which they did not refuse.

The timer's bell rides on its notification (`sound`): macOS keeps both
quiet in a Focus. Nothing else tells an app a Focus is on: INFocusStatusCenter
needs Apple's Communication Notifications entitlement ("XPC connection
without Communication Notifications entitlement tried to get Focus
Status", donotdisturbd, 2026-11-29), and the file it is kept in
(~/Library/DoNotDisturb) is closed to an app without Full Disk Access.

Two things macOS asks of the process, both measured on the Air: it must be
the bundle's own executable (usernoted: "This process is not the executable
of a bundle"), and its signature must carry the bundle's identifier
(usernotificationsd refused "longhand-python-…"). macos/shortcuts.py makes
the app so.

ctypes only, as macos/cocoa.py: no pyobjc.
"""
from __future__ import annotations

import ctypes
import os
import sys
import re

import cocoa

BUNDLE_ID = "org.longhand.app"

# UNAuthorizationOptions: an alert, and a sound (the timer's bell).
SOUND, ALERT = 1 << 1, 1 << 2
# UNAuthorizationStatus: not asked yet, refused, allowed, or allowed quietly
# (provisional).
NOT_DETERMINED, DENIED, AUTHORIZED, PROVISIONAL = 0, 1, 2, 3
# UNNotificationPresentationOptions while Longhand is the app in front:
# the banner, the list and the sound, as when it is not. Without the sound
# (1 << 1) the session's bell was silent while the page was being written
# in, which is most of the time (2026-11-29).
PRESENT = (1 << 4) | (1 << 3) | (1 << 1)

_center = None
_opened = None          # what a click on a notification does
_delegate = None        # held: the centre's delegate is a weak reference
_imps: list = []        # held: the delegate's methods


def available() -> bool:
    """Whether this process can post through the notification centre."""
    return sys.platform == "darwin" and cocoa.bundle_id() == BUNDLE_ID and center() is not None


def center():
    global _center
    if _center is not None:
        return _center or None
    _center = 0
    try:
        ctypes.CDLL("/System/Library/Frameworks/UserNotifications.framework/UserNotifications")
        cls = cocoa._cls(b"UNUserNotificationCenter")
        if cls and cocoa.bundle_id():
            _center = cocoa._msg(ctypes.c_void_p)(cls, cocoa._sel(b"currentNotificationCenter")) or 0
    except OSError:
        _center = 0
    return _center or None


def authorize(answered=None) -> bool:
    """Ask macOS, once, whether Longhand may send notifications (it asks the
    person the first time only); `answered(granted)` when it has. Also
    makes Longhand the centre's delegate, so a notification shows while
    Longhand is the app in front and a click on one reaches `opened`."""
    c = center()
    if not c:
        return False
    _be_delegate(c)

    def done(granted, _error):
        if answered:
            answered(bool(granted))
    cocoa._msg(None, ctypes.c_ulong, ctypes.c_void_p)(
        c, cocoa._sel(b"requestAuthorizationWithOptions:completionHandler:"), ALERT | SOUND,
        cocoa.block(done, ctypes.c_bool, ctypes.c_void_p))
    return True


def on_open(callback) -> None:
    """`callback()` (from any thread) when a notification is clicked."""
    global _opened
    _opened = callback


def post(title: str, body: str, sound: str = "", otherwise=None, refused=None) -> bool:
    """A notification, `sound` (a file) its sound. macOS is asked first
    whether Longhand may notify: not yet asked, `otherwise()` instead;
    refused, `refused()` (or `otherwise()` when none is given); both on a
    thread of macOS's. False when there is no centre to ask."""
    c = center()
    if not c:
        return False
    msg, sel = cocoa._msg, cocoa._sel

    def settled(settings):
        status = msg(ctypes.c_long)(settings, sel(b"authorizationStatus")) if settings else 0
        if status not in (AUTHORIZED, PROVISIONAL):
            then = refused if status == DENIED and refused else otherwise
            if then:
                then()
            return
        _add(c, title, body, sound)
    msg(None, ctypes.c_void_p)(c, sel(b"getNotificationSettingsWithCompletionHandler:"),
                               cocoa.block(settled, ctypes.c_void_p))
    return True


def request_id(title: str) -> str:
    """One identifier for each kind of notification, by its title: a new
    one replaces the last of its kind in Notification Centre, as a session
    done replaces the session before, instead of every session ever piling
    up there (2026-11-29: each had an identifier of its own)."""
    kind = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-") or "note"
    return "longhand-" + kind


def _add(c, title: str, body: str, sound: str) -> None:
    msg, sel = cocoa._msg, cocoa._sel
    pool = msg(ctypes.c_void_p)(msg(ctypes.c_void_p)(cocoa._cls(b"NSAutoreleasePool"), sel(b"alloc")), sel(b"init"))
    try:
        content = msg(ctypes.c_void_p)(msg(ctypes.c_void_p)(cocoa._cls(b"UNMutableNotificationContent"), sel(b"alloc")),
                                       sel(b"init"))
        if not content:
            return
        msg(None, ctypes.c_void_p)(content, sel(b"setTitle:"), cocoa._nsstring(title))
        msg(None, ctypes.c_void_p)(content, sel(b"setBody:"), cocoa._nsstring(body))
        if sound:
            # By name: a file in Longhand.app's Resources (the install copies
            # the bell there), else ~/Library/Sounds.
            named = msg(ctypes.c_void_p, ctypes.c_void_p)(cocoa._cls(b"UNNotificationSound"), sel(b"soundNamed:"),
                                                          cocoa._nsstring(os.path.basename(sound)))
            msg(None, ctypes.c_void_p)(content, sel(b"setSound:"), named)
        request = msg(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)(
            cocoa._cls(b"UNNotificationRequest"), sel(b"requestWithIdentifier:content:trigger:"),
            cocoa._nsstring(request_id(title)), content, None)

        def done(error):
            if error:
                print("longhand: the notification was not shown: "
                      + cocoa.text(msg(ctypes.c_void_p)(error, sel(b"localizedDescription"))), file=sys.stderr)
        msg(None, ctypes.c_void_p, ctypes.c_void_p)(c, sel(b"addNotificationRequest:withCompletionHandler:"), request,
                                                     cocoa.block(done, ctypes.c_void_p))
        msg(None)(content, sel(b"release"))
    finally:
        msg(None)(pool, sel(b"drain"))


# willPresent… and didReceive…, as the delegate's methods: (self, _cmd,
# center, notification or response, completion handler).
_METHOD = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)


def _will_present(_self, _cmd, _center, _notification, handler):
    cocoa.call_block(handler, PRESENT, argtypes=(ctypes.c_ulong,))


def _did_receive(_self, _cmd, _center, _response, handler):
    try:
        if _opened:
            _opened()
    finally:
        cocoa.call_block(handler)


def _be_delegate(c) -> None:
    global _delegate
    if _delegate:
        return
    objc = cocoa._load()
    objc.objc_allocateClassPair.argtypes = (ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t)
    objc.objc_allocateClassPair.restype = ctypes.c_void_p
    objc.objc_registerClassPair.argtypes = (ctypes.c_void_p,)
    objc.class_addMethod.argtypes = (ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_char_p)
    objc.class_addMethod.restype = ctypes.c_bool
    objc.objc_getProtocol.argtypes = (ctypes.c_char_p,)
    objc.objc_getProtocol.restype = ctypes.c_void_p
    objc.class_addProtocol.argtypes = (ctypes.c_void_p, ctypes.c_void_p)
    cls = cocoa._cls(b"LonghandNotificationDelegate")
    if not cls:
        cls = objc.objc_allocateClassPair(cocoa._cls(b"NSObject"), b"LonghandNotificationDelegate", 0)
        for name, fn in ((b"userNotificationCenter:willPresentNotification:withCompletionHandler:", _will_present),
                         (b"userNotificationCenter:didReceiveNotificationResponse:withCompletionHandler:", _did_receive)):
            imp = _METHOD(fn)
            _imps.append(imp)
            objc.class_addMethod(cls, cocoa._sel(name), ctypes.cast(imp, ctypes.c_void_p), b"v@:@@@?")
        protocol = objc.objc_getProtocol(b"UNUserNotificationCenterDelegate")
        if protocol:
            objc.class_addProtocol(cls, protocol)
        objc.objc_registerClassPair(cls)
    obj = cocoa._msg(ctypes.c_void_p)(cocoa._msg(ctypes.c_void_p)(cls, cocoa._sel(b"alloc")), cocoa._sel(b"init"))
    cocoa._msg(None, ctypes.c_void_p)(c, cocoa._sel(b"setDelegate:"), obj)
    _delegate = obj
