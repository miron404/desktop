#!/usr/bin/env python3
"""Exercise the real AwesomeWM 4.3 on an isolated Xvfb display with XTEST inputs."""

import ctypes
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

REPO = Path(__file__).resolve().parents[1]
RUN = Path(os.environ["AWESOME_TEST_DIR"])
SCREENSHOTS = REPO / "screenshots"


def check(command, **kwargs):
    return subprocess.run(command, check=True, text=True, capture_output=True, **kwargs).stdout


def lua(code):
    result = check(["awesome-client", code])
    if re.search(r"error|nil value|traceback", result, re.IGNORECASE):
        raise AssertionError(result)
    return result


def wait_for(predicate, description, timeout=4):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate():
            return
        time.sleep(0.05)
    raise AssertionError(description)


def expect(expr, description, timeout=4):
    wait_for(lambda: "boolean true" in lua("return " + expr), description, timeout)


class ClassHint(ctypes.Structure):
    _fields_ = [("instance", ctypes.c_char_p), ("name", ctypes.c_char_p)]


class Input:
    def __init__(self):
        self.x11 = ctypes.CDLL("libX11.so.6")
        self.xtest = ctypes.CDLL("libXtst.so.6")
        display = ctypes.c_void_p
        number = ctypes.c_uint
        self.x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
        self.x11.XOpenDisplay.restype = display
        self.x11.XStringToKeysym.argtypes = [ctypes.c_char_p]
        self.x11.XStringToKeysym.restype = ctypes.c_ulong
        self.x11.XKeysymToKeycode.argtypes = [display, ctypes.c_ulong]
        self.x11.XKeysymToKeycode.restype = ctypes.c_uint8
        self.x11.XSync.argtypes = [display, ctypes.c_int]
        self.x11.XSetClassHint.argtypes = [display, ctypes.c_ulong, ctypes.POINTER(ClassHint)]
        self.xtest.XTestFakeKeyEvent.argtypes = [display, number, ctypes.c_int, ctypes.c_ulong]
        self.xtest.XTestFakeButtonEvent.argtypes = [display, number, ctypes.c_int, ctypes.c_ulong]
        self.xtest.XTestFakeMotionEvent.argtypes = [display, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_ulong]
        self.display = self.x11.XOpenDisplay(None)
        assert self.display, "XOpenDisplay failed"

    def sync(self):
        self.x11.XSync(self.display, 0)
        time.sleep(0.05)

    def event(self, key, down):
        sym = self.x11.XStringToKeysym(key.encode())
        code = self.x11.XKeysymToKeycode(self.display, sym)
        assert code, f"Key has no XKB mapping: {key}"
        self.xtest.XTestFakeKeyEvent(self.display, code, down, 0)
        self.sync()

    def press(self, *keys):
        for key in keys:
            self.event(key, True)
        for key in reversed(keys):
            self.event(key, False)

    def move(self, x, y):
        self.xtest.XTestFakeMotionEvent(self.display, 0, x, y, 0)
        self.sync()

    def button(self, button, down):
        self.xtest.XTestFakeButtonEvent(self.display, button, down, 0)
        self.sync()

    def window_class(self, xid, name):
        hint = ClassHint(name.encode(), name.encode())
        assert self.x11.XSetClassHint(self.display, xid, ctypes.byref(hint))
        self.sync()

    def click(self, x, y, button=1):
        self.move(x, y)
        self.button(button, True)
        self.button(button, False)


def screenshot(name):
    SCREENSHOTS.mkdir(exist_ok=True)
    path = SCREENSHOTS / f"{name}.png"
    check(["import", "-window", "root", str(path)])
    geometry = check(["identify", "-format", "%wx%h", str(path)])
    assert geometry == "1920x1080", geometry


def configure():
    desktop = RUN / "Desktop"
    desktop.mkdir()
    (desktop / "Projects").mkdir()
    (desktop / "Notes.txt").write_text("Desktop monitoring test.\n")
    launcher = desktop / "Demo.desktop"
    launcher.write_text("[Desktop Entry]\nType=Application\nName=Demo launcher\n"
                        "Exec=xmessage Demo\nIcon=utilities-terminal\n")
    launcher.chmod(0o700)
    test_terminal = RUN / "terminal-stand-in"
    test_terminal.write_text('#!/bin/sh\ntouch "$AWESOME_TEST_DIR/terminal-launched"\n')
    test_terminal.chmod(0o700)
    local_config = RUN / "settings.lua"
    local_config.write_text(
        'return {\n'
        f'  terminal = {{ "{test_terminal}" }},\n'
        f'  desktop = {{ folder = "{desktop}" }},\n'
        f'  screenshots = "{RUN / "captures"}",\n'
        '}\n'
    )
    os.environ.update(AWESOME_DESKTOP_SETTINGS=str(local_config), AWESOME_DESKTOP_FIXTURE="1")


def start_desktop(log):
    wm = subprocess.Popen(["awesome", "-c", str(REPO / "awesome/rc.lua")], stdout=log, stderr=log)
    def ready():
        try:
            return "boolean true" in lua("return screen[1] and screen[1].desktop_panel ~= nil")
        except subprocess.CalledProcessError:
            if wm.poll() is not None:
                raise AssertionError(f"AwesomeWM exited with status {wm.returncode}")
            return False
    try:
        wait_for(ready, "AwesomeWM did not publish the panel", 6)
    except BaseException:
        stop(wm)
        raise
    return wm


def stop(process):
    if process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=3)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()


def fixture_phase(log):
    configure()
    wm = start_desktop(log)
    windows = []
    try:
        pointer = Input()
        expect("screen[1].geometry.width == 1920 and screen[1].geometry.height == 1080", "Wrong screen size")
        expect("screen[1].workarea.y == 36", "Top panel failed to reserve 36 pixels")
        expect("screen[1].selected_tag.layout.name == 'floating'", "Default layout must be floating")
        expect('require("desktop.stats").data.battery == 84 and require("desktop.stats").data.temperature == 48',
               "Fixture state unavailable")
        pointer.move(957, 1079)
        time.sleep(0.35)
        screenshot("01-desktop-tokyo-night")
        pointer.move(600, 280)
        pointer.press("Super_L", "d")
        expect('require("desktop.popup").is_open("launcher") == true', "Applications menu did not open")
        screenshot("02-applications")
        pointer.click(600, 280)
        pointer.click(1870, 17)
        expect('require("desktop.popup").is_open("power-1") == true', "Power panel did not open")
        screenshot("03-power-fixture")
        pointer.click(1820, 103)
        expect('require("desktop.stats").data.profile == "performance"', "Profile action ignored")
        pointer.press("Control_L", "Alt_L", "t")
        wait_for(lambda: (RUN / "terminal-launched").exists(), "Terminal shortcut not invoked")
        for name, geometry in (("Test Editor", "510x258+430+390"), ("Test Viewer", "480x230+1000+370")):
            # Different WM_CLASS values exercise per-application XKB memory.
            p = subprocess.Popen(["xmessage", "-name", name.replace(" ", ""), "-title", name,
                                  "-geometry", geometry, name], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            windows.append(p)
        expect("#screen[1]:get_all_clients() == 2 and client.focus ~= nil", "Test clients did not open")
        for suffix, name in (("Editor", "Test Editor"), ("Viewer", "Test Viewer")):
            ident = lua(f'for _, c in ipairs(client.get()) do if c.name == "{name}" then return c.window end end')
            pointer.window_class(int(re.search(r"double (\d+)", ident).group(1)), suffix)
        expect('client.focus.class == "Editor" or client.focus.class == "Viewer"', "WM_CLASS update not observed")
        lua('client.focus:geometry({x=160, y=36, width=480, height=240}); client.focus:raise()')
        for x, y, button in [(220, 115, 1), (256, 48, 1), (270, 53, 3)]:
            pointer.click(x, y, button)
            expect(f'mouse.coords().x == {x} and mouse.coords().y == {y}', "Click warped pointer")
            expect('client.focus.x == 160 and client.focus.y == 36 and client.focus.width == 480 '
                   'and client.focus.height == 240 and not client.focus.maximized', "Click moved or resized window")
        initial = lua("return client.focus.window").strip()
        pointer.event("Alt_L", True)
        pointer.press("Tab")
        screenshot("04-window-switcher")
        pointer.event("Alt_L", False)
        wait_for(lambda: lua("return client.focus.window").strip() != initial, "Alt+Tab did not switch focus")
        pointer.press("Super_L", "l")
        expect("awesome.xkb_get_layout_group() == 1", "Russian group did not activate")
        screenshot("05-layout-osd")
        pointer.press("Alt_L", "Tab")
        expect("awesome.xkb_get_layout_group() == 0", "Other application inherited the previous layout")
        pointer.press("Alt_L", "Tab")
        expect("awesome.xkb_get_layout_group() == 1", "Application layout was not restored")
        pointer.press("Super_L", "Left")
        expect("client.focus.x == 0 and client.focus.y == 36 and client.focus.width == 958", "Left snap failed")
        pointer.press("Super_L", "Shift_L", "Right")
        expect("client.focus.x == 960 and client.focus.width == 958 and client.focus.height == 520",
               "Quarter snap failed")
        pointer.move(955, 1079)
        time.sleep(0.35)
        screenshot("06-snapped-and-dock")
        focused = int(re.search(r"double (\d+)", lua("return client.focus.window")).group(1))
        pointer.click(1874, 52)
        expect(f"(function() for _, c in ipairs(client.get()) do if c.window == {focused} then return c.maximized end end end)()",
               "Maximize titlebar button failed")
        pointer.click(1842, 52)
        expect(f"(function() for _, c in ipairs(client.get()) do if c.window == {focused} then return c.minimized end end end)()",
               "Minimize titlebar button failed")
        pointer.move(760, 260)
        pointer.press("Super_L", "2")
        expect('screen[1].selected_tag.name == "2"', "Workspace switch failed")
        pointer.press("Super_L", "space")
        expect('screen[1].selected_tag.layout.name == "tile"', "Tile layout failed")
        pointer.press("Super_L", "1")
        pointer.press("Insert")
        pointer.move(400, 190)
        pointer.button(1, True)
        pointer.move(719, 369)
        pointer.button(1, False)
        captures = RUN / "captures"
        wait_for(lambda: list(captures.glob("*.png")), "Insert did not create a screenshot")
        assert check(["identify", "-format", "%wx%h", str(next(captures.glob("*.png")))]) == "320x180"
        pointer.click(700, 310, button=3)
        expect('require("desktop.popup").is_open("desktop-menu") == true', "Desktop menu did not open")
        screenshot("07-desktop-context")
        pointer.click(700, 310)
        for name in ("catppuccin-mocha", "everforest"):
            lua(f'require("desktop.state").set("theme", "{name}", function(ok) if ok then awesome.restart() end end)')
            expect(f'require("desktop.theme").palette.id == "{name}"', f"Theme {name} did not load", 6)
            pointer.move(955, 1079)
            time.sleep(0.35)
            screenshot(f"theme-{name}")
    finally:
        for process in windows:
            stop(process)
        stop(wm)


def no_fixture_phase(log):
    os.environ.pop("AWESOME_DESKTOP_FIXTURE", None)
    wm = start_desktop(log)
    try:
        expect('require("desktop.stats").data.ram ~= nil', "RAM provider did not produce a live sample")
        expect('require("desktop.stats").data.cpu ~= nil', "CPU provider did not produce a live sample", 6)
        expect('not require("desktop.stats").data.wifi_available or require("desktop.stats").data.wifi_enabled ~= nil',
               "Invalid Wi-Fi fallback")
        screenshot("08-live-providers")
    finally:
        stop(wm)


SCREENSHOTS.mkdir(exist_ok=True)
temp_log = RUN / "awesome.log"
try:
    with temp_log.open("w") as log:
        fixture_phase(log)
        no_fixture_phase(log)
    errors = re.compile(r"error while running function|stack traceback|awesomewm startup error|attempt to", re.I)
    if errors.search(temp_log.read_text()):
        raise AssertionError("AwesomeWM reported a Lua runtime error")
    print("Passed live X11 checks at 1920×1080. PNG files are in screenshots/.")
finally:
    shutil.copyfile(temp_log, SCREENSHOTS / "awesome-runtime.log")
