#!/usr/bin/env python3
"""Read the screensaver idle timeout shared by the app and Cinnamon applet."""

import json
import os
from pathlib import Path

IDLE_TIMEOUT_OPTIONS = (3, 5, 15, 30, 45, 60)
DEFAULT_TIMEOUT_SECONDS = 180
SETTINGS_FILE = (
    Path.home() / ".config" / "the_frame_screensaver" / "settings.json"
)


def get_idle_timeout_seconds(settings_file=None, default_seconds=None):
    if default_seconds is None:
        try:
            default_seconds = int(
                os.environ.get("IDLE_TIMEOUT_SECONDS", DEFAULT_TIMEOUT_SECONDS)
            )
        except ValueError:
            default_seconds = DEFAULT_TIMEOUT_SECONDS

    path = Path(settings_file) if settings_file is not None else SETTINGS_FILE
    try:
        with path.open(encoding="utf-8") as settings_stream:
            settings = json.load(settings_stream)
    except (OSError, json.JSONDecodeError):
        return default_seconds

    if not isinstance(settings, dict):
        return default_seconds

    minutes = settings.get("idleTimeoutMinutes")
    if type(minutes) is int and minutes in IDLE_TIMEOUT_OPTIONS:
        return minutes * 60
    return default_seconds
