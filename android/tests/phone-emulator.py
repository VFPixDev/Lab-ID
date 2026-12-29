"""Check the empty login form on the clean CI emulator. Never request an OTP."""
import re
import subprocess
import time
import xml.etree.ElementTree as ET


def adb(*args):
    return subprocess.check_output(["adb", *args], timeout=25)


def bounds(node):
    return tuple(map(int, re.findall(r"\d+", node.get("bounds", ""))))


def wait_for_phone(expected, focused):
    for _ in range(5):
        try:
            adb("shell", "rm", "-f", "/sdcard/ui.xml")
            adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
            tree = ET.fromstring(adb("exec-out", "cat", "/sdcard/ui.xml"))
        except (ET.ParseError, subprocess.SubprocessError):
            time.sleep(1)
            continue
        nodes = [n for n in tree.iter("node") if n.get("package") == "ru.pixdev.labid"]
        prefix = next((n for n in nodes if n.get("text") == "+7"), None)
        field = next((n for n in nodes if n.get("class") == "android.widget.EditText"), None)
        if prefix is None or field is None or (focused and field.get("focused") != "true"):
            time.sleep(1)
            continue
        if field.get("text") not in expected:
            time.sleep(1)
            continue
        left, top, right, bottom = bounds(prefix)
        x, y, _, end = bounds(field)
        if not (left < right <= x and max(top, y) < min(bottom, end)):
            raise RuntimeError("Country code must be left of the editable national number")
        print("Phone prefix right edge", right, "editable area starts at", x, "focused", focused)
        return (left + right) // 2, (top + bottom) // 2
    raise RuntimeError("Unexpected phone field state, expected " + str(expected))


empty = {"", "000) 000-00-00"}
x, y = wait_for_phone(empty, False)
adb("shell", "input", "tap", str(x), str(y))
wait_for_phone(empty, True)
adb("shell", "input", "keyevent", "KEYCODE_9")
wait_for_phone({"(9"}, True)
adb("shell", "input", "keyevent", "KEYCODE_DEL")
wait_for_phone(empty, True)
print("Fixed +7, prefix tap, first digit and backspace passed")
