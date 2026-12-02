from pathlib import Path
import subprocess

WINDOW_ORIGIN = (100, 85)
WINDOW_SIZE = (560, 330)


def icon_locations(app_name: str) -> dict[str, tuple[int, int]]:
    return {app_name: (162, 223), "Applications": (398, 223)}


def finder_layout(app_name: str) -> dict:
    return {
        "window_rect": (WINDOW_ORIGIN, WINDOW_SIZE),
        "icon_locations": icon_locations(app_name),
        "icon_size": 64,
        "text_size": 13,
        "icon": None,
        "badge_icon": None,
    }


def render_background(output: Path, theme: str) -> None:
    script = Path(__file__).with_name("background.swift")
    subprocess.run(["xcrun", "swift", str(script), str(output), theme], check=True)
