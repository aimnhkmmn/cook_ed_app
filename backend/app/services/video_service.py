import glob
import os
import re
import subprocess
import tempfile
import uuid
from dataclasses import dataclass, field
from typing import List, Optional, Tuple

import yt_dlp

from app.services.errors import IngestError

# Caption/description text sent to Gemini is capped so one long post cannot blow up the prompt.
MAX_CAPTION_CHARS = 6000

ALLOWED_UPLOAD_EXTENSIONS = {".mp4", ".mov", ".m4v", ".webm", ".mkv", ".avi", ".3gp"}


@dataclass
class VideoSource:
    """Everything we learned about a video that can feed the recipe parser."""
    audio_path: Optional[str]
    title: str
    # Post caption / description written by the creator (often lists the ingredients).
    description: str = ""
    # Subtitle or auto-caption text, when the platform provides it.
    captions: str = ""
    temp_files: List[str] = field(default_factory=list)

    def caption_text(self) -> str:
        parts = []
        if self.description.strip():
            parts.append(f"Post caption / description:\n{self.description.strip()}")
        if self.captions.strip():
            parts.append(f"Subtitles / auto-captions:\n{self.captions.strip()}")
        return "\n\n".join(parts)[:MAX_CAPTION_CHARS]


def detect_platform(url: str) -> str:
    url_lower = url.lower()
    if "tiktok.com" in url_lower:
        return "TikTok"
    elif "instagram.com" in url_lower:
        return "Instagram Reels"
    elif "youtube.com" in url_lower or "youtu.be" in url_lower:
        return "YouTube Shorts"
    return "Social Video"


def friendly_download_error(raw: str, platform: str) -> IngestError:
    """Turns a raw yt-dlp / ffmpeg error into a message a user can act on."""
    msg = raw.lower()
    if "ffmpeg" in msg or "ffprobe" in msg:
        return IngestError(
            "ffmpeg_missing",
            "The server could not process audio because FFmpeg is not installed or not on PATH.",
            500,
        )
    if any(k in msg for k in ("private", "login required", "sign in", "log in", "logged-in", "cookies", "age-restricted", "confirm your age")):
        return IngestError(
            "private_video",
            f"This {platform} video is private, age-restricted or needs a login, so Cook-Ed cannot read it. "
            "Try a public video, or download it and use Upload video instead.",
            422,
        )
    if any(k in msg for k in ("unsupported url", "is not a valid url", "no video could be found")):
        return IngestError(
            "unsupported_url",
            "That link doesn't look like a TikTok, Instagram Reel or YouTube Short video. Check the link and try again.",
            422,
        )
    if any(k in msg for k in ("unavailable", "not available", "has been removed", "does not exist", "404", "deleted", "not found")):
        return IngestError(
            "video_unavailable",
            f"This {platform} video is unavailable. It may have been deleted or the link may be broken.",
            422,
        )
    if any(k in msg for k in ("429", "rate-limit", "rate limit", "too many requests")):
        return IngestError(
            "rate_limited",
            f"{platform} is limiting requests right now. Wait a minute and try again, or upload the video file.",
            429,
        )
    if any(k in msg for k in ("timed out", "timeout", "connection", "unable to download", "name or service")):
        return IngestError(
            "network",
            "Could not reach the video site. Check the internet connection of the Cook-Ed server and try again.",
            502,
        )
    return IngestError(
        "download_failed",
        f"Could not download audio from this {platform} video. Try another link or upload the video file.",
        422,
    )


def _vtt_to_text(vtt: str) -> str:
    """Strips WebVTT timing/cue markup and collapses repeated rolling-caption lines."""
    lines: List[str] = []
    for raw in vtt.splitlines():
        line = raw.strip()
        if not line or line.startswith(("WEBVTT", "NOTE", "Kind:", "Language:")) or "-->" in line:
            continue
        if re.fullmatch(r"\d+", line):
            continue
        line = re.sub(r"<[^>]+>", "", line)
        line = re.sub(r"&nbsp;", " ", line).strip()
        if line and (not lines or lines[-1] != line):
            lines.append(line)
    return " ".join(lines)


def _read_caption_files(base_path_prefix: str) -> Tuple[str, List[str]]:
    files = sorted(glob.glob(f"{base_path_prefix}*.vtt"))
    text = ""
    for f in files:
        try:
            with open(f, "r", encoding="utf-8", errors="ignore") as fh:
                text = _vtt_to_text(fh.read())
            if text:
                break
        except OSError:
            continue
    return text, files


def download_video_source(url: str) -> VideoSource:
    """
    Downloads the audio track plus any caption text from a TikTok, Instagram Reel or
    YouTube Short using yt-dlp. Raises IngestError with a user-readable message on failure.
    """
    platform = detect_platform(url)
    temp_dir = tempfile.gettempdir()
    file_id = uuid.uuid4().hex[:8]
    prefix = os.path.join(temp_dir, f"cooked_audio_{file_id}")

    ydl_opts = {
        "format": "bestaudio/best",
        "outtmpl": prefix + ".%(ext)s",
        "postprocessors": [{
            "key": "FFmpegExtractAudio",
            "preferredcodec": "mp3",
            "preferredquality": "128",
        }],
        # Subtitles are a bonus: many short videos show quantities only as text.
        "writesubtitles": True,
        "writeautomaticsub": True,
        "subtitleslangs": ["en.*", "ms", "zh.*"],
        "subtitlesformat": "vtt/best",
        "noplaylist": True,
        "socket_timeout": 20,
        "retries": 2,
        "quiet": True,
        "no_warnings": True,
        "http_headers": {
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36",
        },
    }

    try:
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            info = ydl.extract_info(url, download=True)
    except Exception as e:  # yt-dlp raises many exception types
        # Remove partial downloads before reporting.
        for leftover in glob.glob(prefix + "*"):
            _safe_remove(leftover)
        raise friendly_download_error(str(e), platform)

    if info is None:
        raise IngestError("video_unavailable", f"This {platform} video is unavailable.", 422)
    if info.get("_type") == "playlist":
        entries = [e for e in (info.get("entries") or []) if e]
        info = entries[0] if entries else {}

    final_path = prefix + ".mp3"
    if not os.path.exists(final_path):
        for ext in (".m4a", ".webm", ".wav", ".opus", ".aac"):
            candidate = prefix + ext
            if os.path.exists(candidate):
                final_path = candidate
                break
        else:
            final_path = None

    captions, caption_files = _read_caption_files(prefix)
    temp_files = [p for p in glob.glob(prefix + "*")]

    return VideoSource(
        audio_path=final_path,
        title=info.get("title") or "Cook-Ed Ingested Recipe",
        description=(info.get("description") or "")[:MAX_CAPTION_CHARS],
        captions=captions[:MAX_CAPTION_CHARS],
        temp_files=temp_files,
    )


def extract_audio_from_file(video_path: str) -> str:
    """Pulls a mono 16 kHz mp3 out of an uploaded video with ffmpeg. Returns the mp3 path."""
    out_path = os.path.splitext(video_path)[0] + "_audio.mp3"
    cmd = [
        "ffmpeg", "-y", "-i", video_path,
        "-vn", "-ac", "1", "-ar", "16000", "-b:a", "64k",
        out_path,
    ]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=180)
    except FileNotFoundError:
        raise IngestError(
            "ffmpeg_missing",
            "The server could not process audio because FFmpeg is not installed or not on PATH.",
            500,
        )
    except subprocess.TimeoutExpired:
        raise IngestError("timeout", "Processing the uploaded video took too long. Try a shorter clip.", 422)

    if proc.returncode != 0 or not os.path.exists(out_path) or os.path.getsize(out_path) == 0:
        stderr = (proc.stderr or "").lower()
        if "does not contain any stream" in stderr or "matches no streams" in stderr or "stream map" in stderr:
            # Video without a sound track: still useful if the video itself is sent to Gemini.
            return ""
        raise IngestError(
            "bad_video_file",
            "That file could not be read as a video. Use an MP4, MOV, M4V, WebM, MKV, AVI or 3GP file.",
            422,
        )
    return out_path


def _safe_remove(path: Optional[str]) -> None:
    try:
        if path and os.path.exists(path):
            os.remove(path)
    except OSError:
        pass


def cleanup_files(paths: List[str]) -> None:
    for p in paths:
        _safe_remove(p)
