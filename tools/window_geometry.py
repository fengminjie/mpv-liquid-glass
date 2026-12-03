"""Win32 + DWM window and client geometry inspection utility for live mpv UI verification."""
import ctypes
from ctypes import wintypes
import json
from pathlib import Path
import sys


def inspect(pid, capture=None):
    """Inspect top-level visible window geometry for `pid` and optionally grab a desktop screenshot."""
    if sys.platform != "win32":
        return {"pid": pid, "error": "window_geometry is only supported on Windows"}

    user32 = ctypes.WinDLL("user32", use_last_error=True)
    dwmapi = ctypes.WinDLL("dwmapi", use_last_error=True)
    try:
        user32.SetProcessDPIAware()
    except Exception:
        pass

    matches = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def enum_cb(hwnd, _lparam):
        if not user32.IsWindowVisible(hwnd):
            return True
        win_pid = wintypes.DWORD(0)
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(win_pid))
        if win_pid.value == int(pid):
            rect = wintypes.RECT()
            user32.GetWindowRect(hwnd, ctypes.byref(rect))
            area = max(0, rect.right - rect.left) * max(0, rect.bottom - rect.top)
            matches.append((area, hwnd))
        return True

    user32.EnumWindows(enum_cb, 0)
    if not matches:
        return {"pid": pid, "found": False}

    matches.sort(reverse=True)
    hwnd = matches[0][1]

    title_buf = ctypes.create_unicode_buffer(512)
    user32.GetWindowTextW(hwnd, title_buf, len(title_buf))

    win_rect = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(win_rect))

    cli_rect = wintypes.RECT()
    user32.GetClientRect(hwnd, ctypes.byref(cli_rect))
    origin = wintypes.POINT(0, 0)
    user32.ClientToScreen(hwnd, ctypes.byref(origin))
    cli_abs = [
        origin.x,
        origin.y,
        origin.x + (cli_rect.right - cli_rect.left),
        origin.y + (cli_rect.bottom - cli_rect.top),
    ]

    frame_rect = wintypes.RECT()
    dwm_ok = (
        dwmapi.DwmGetWindowAttribute(
            hwnd,
            9,  # DWMWA_EXTENDED_FRAME_BOUNDS
            ctypes.byref(frame_rect),
            ctypes.sizeof(frame_rect),
        )
        == 0
    )
    frame_abs = (
        [frame_rect.left, frame_rect.top, frame_rect.right, frame_rect.bottom]
        if dwm_ok
        else [win_rect.left, win_rect.top, win_rect.right, win_rect.bottom]
    )

    result = {
        "pid": int(pid),
        "found": True,
        "hwnd": int(hwnd),
        "title": title_buf.value,
        "window_rect": [win_rect.left, win_rect.top, win_rect.right, win_rect.bottom],
        "window_size": [win_rect.right - win_rect.left, win_rect.bottom - win_rect.top],
        "frame_rect": frame_abs,
        "frame_size": [frame_abs[2] - frame_abs[0], frame_abs[3] - frame_abs[1]],
        "client_rect": cli_abs,
        "client_size": [cli_rect.right - cli_rect.left, cli_rect.bottom - cli_rect.top],
    }

    if capture:
        cap_path = Path(capture)
        cap_path.parent.mkdir(parents=True, exist_ok=True)
        try:
            from PIL import ImageGrab

            bbox = (cli_abs[0], cli_abs[1], cli_abs[2], cli_abs[3])
            if bbox[2] > bbox[0] and bbox[3] > bbox[1]:
                img = ImageGrab.grab(bbox=bbox, all_screens=True)
                img.save(cap_path)
                result["capture"] = str(cap_path)
                result["captured"] = True
            else:
                result["captured"] = False
                result["capture_error"] = "empty client rect"
        except Exception as exc:
            result["captured"] = False
            result["capture_error"] = str(exc)

    return result


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: python window_geometry.py <pid> [capture.png]", file=sys.stderr)
        raise SystemExit(2)
    target_pid = int(sys.argv[1])
    out_img = sys.argv[2] if len(sys.argv) > 2 else None
    print(json.dumps(inspect(target_pid, out_img), indent=2))
