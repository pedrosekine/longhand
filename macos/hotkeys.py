"""Global hotkeys on macOS via Carbon's RegisterEventHotKey.

No Accessibility or Input Monitoring permissions are required. Carbon delivers
kEventHotKeyPressed directly on the Cocoa/Qt main run loop, so the callback
dispatches to Qt via QTimer.singleShot(0, ...) cleanly and without polling.

Defaults (hold Ctrl + Opt, matching Hyprland's Super+Alt and Windows' Win+Alt):
    page         Ctrl+Opt+=     the page over everything, and away again
    alongside    Ctrl+Opt+\\     the page as a window
    pomoToggle   Ctrl+Opt+P     the timer: start, pause, resume
    pomoSkip     Ctrl+Opt+N     the timer: on to the next phase
    pomoPopup    Ctrl+Opt+O     the timer's popup, under the menu bar
    deadlines    Ctrl+Opt+U     the deadlines' popup
"""
from __future__ import annotations

import ctypes
import sys

from PySide6.QtCore import QTimer

from mackeys import DEFAULTS, keep_problems, keys_file, layout, layout_map, parse, shown, wanted, words  # noqa: F401

kEventClassKeyboard = 0x6B657962  # 'keyb'
kEventHotKeyPressed = 5
kEventParamDirectObject = 0x2D2D2D2D  # '----'
typeEventHotKeyID = 0x686B6964  # 'hkid'
SIGNATURE = 0x4C484B59  # 'LHKY'


class EventTypeSpec(ctypes.Structure):
    _fields_ = [("eventClass", ctypes.c_uint32), ("eventKind", ctypes.c_uint32)]


class EventHotKeyID(ctypes.Structure):
    _fields_ = [("signature", ctypes.c_uint32), ("id", ctypes.c_uint32)]


EventHandlerUPP = ctypes.CFUNCTYPE(ctypes.c_int32, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)


class Keys:
    """Registers the six global hotkeys with Carbon and invokes `on_key(action)`."""

    def __init__(self, on_key):
        self.on_key = on_key
        self.carbon = ctypes.CDLL("/System/Library/Frameworks/Carbon.framework/Carbon") if sys.platform == "darwin" else None
        self.ids: dict[int, str] = {}
        self.refs: list[ctypes.c_void_p] = []
        self.held: dict[str, str] = {}
        self.problems: dict[str, str] = {}
        self.on_register = None
        self.layout = ""
        self.read: list = []
        self.on = False
        self._handler_ref = ctypes.c_void_p()
        self._callback = None
        if self.carbon is not None:
            self._bind_carbon()
            self._install_handler()

    def _bind_carbon(self) -> None:
        c = self.carbon
        c.GetApplicationEventTarget.argtypes = ()
        c.GetApplicationEventTarget.restype = ctypes.c_void_p
        c.InstallEventHandler.argtypes = (
            ctypes.c_void_p, EventHandlerUPP, ctypes.c_uint32,
            ctypes.POINTER(EventTypeSpec), ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p),
        )
        c.InstallEventHandler.restype = ctypes.c_int32
        c.RemoveEventHandler.argtypes = (ctypes.c_void_p,)
        c.RemoveEventHandler.restype = ctypes.c_int32
        c.GetEventParameter.argtypes = (
            ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_void_p,
            ctypes.c_uint32, ctypes.c_void_p, ctypes.c_void_p,
        )
        c.GetEventParameter.restype = ctypes.c_int32
        c.RegisterEventHotKey.argtypes = (
            ctypes.c_uint32, ctypes.c_uint32, EventHotKeyID,
            ctypes.c_void_p, ctypes.c_uint32, ctypes.POINTER(ctypes.c_void_p),
        )
        c.RegisterEventHotKey.restype = ctypes.c_int32
        c.UnregisterEventHotKey.argtypes = (ctypes.c_void_p,)
        c.UnregisterEventHotKey.restype = ctypes.c_int32

    def _install_handler(self) -> None:
        spec = EventTypeSpec(kEventClassKeyboard, kEventHotKeyPressed)

        def handle(_next_handler, event, _user_data):
            hk_id = EventHotKeyID()
            err = self.carbon.GetEventParameter(
                event, kEventParamDirectObject, typeEventHotKeyID, None,
                ctypes.sizeof(hk_id), None, ctypes.byref(hk_id),
            )
            if err == 0 and hk_id.signature == SIGNATURE and hk_id.id in self.ids:
                action = self.ids[hk_id.id]
                QTimer.singleShot(0, lambda a=action: self.on_key(a))
                return 0
            return -9874  # eventNotHandledErr

        self._callback = EventHandlerUPP(handle)
        self.carbon.InstallEventHandler(
            self.carbon.GetApplicationEventTarget(), self._callback, 1,
            ctypes.byref(spec), None, ctypes.byref(self._handler_ref),
        )

    def register(self) -> None:
        self.release()
        self.layout = layout()
        lmap = layout_map(self.layout)
        self.read = []
        if self.carbon is None:
            return
        target = self.carbon.GetApplicationEventTarget()
        n = 0x4C48
        for action, keys in wanted().items():
            for key in keys:
                n += 1
                got = parse(key, lmap)
                self.read.append(got)
                if not got:
                    self.problems[action] = (
                        f"{key!r} is not a key macOS can keep: it must hold Ctrl, "
                        "and be a key of this keyboard"
                    )
                    continue
                hk_id = EventHotKeyID(SIGNATURE, n)
                ref = ctypes.c_void_p()
                err = self.carbon.RegisterEventHotKey(got[1], got[0], hk_id, target, 0, ctypes.byref(ref))
                if err != 0:
                    self.problems[action] = f"{shown(key)} is taken by macOS or another program"
                else:
                    self.ids[n] = action
                    self.refs.append(ref)
                    self.held.setdefault(action, shown(key))
        self.on = True
        if self.on_register:
            self.on_register()

    def release(self) -> None:
        if self.carbon is not None:
            for ref in self.refs:
                if ref.value:
                    self.carbon.UnregisterEventHotKey(ref)
        self.refs, self.ids, self.held, self.problems = [], {}, {}, {}
        self.on = False

    def close(self) -> None:
        self.release()
        if self.carbon is not None and self._handler_ref.value:
            self.carbon.RemoveEventHandler(self._handler_ref)
            self._handler_ref = ctypes.c_void_p()

    def follow_layout(self) -> bool:
        """Re-register if the active macOS keyboard layout changed any bound key."""
        now = layout()
        if not self.on or now == self.layout:
            return False
        self.layout = now
        lmap = layout_map(now)
        if [parse(k, lmap) for ks in wanted().values() for k in ks] == self.read:
            return False
        self.register()
        return True
