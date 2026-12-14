import logging
import os
from typing import Callable, Optional

from app.models.schemas import RecipeResponse
from app.services import job_service
from app.services.errors import IngestError
from app.services.gemini_service import structure_recipe_from_transcript
from app.services.transcription_service import transcribe_audio_file
from app.services.video_service import (
    VideoSource,
    cleanup_files,
    detect_platform,
    download_video_source,
    extract_audio_from_file,
)

logger = logging.getLogger(__name__)

# (stage, progress 0..1, human-readable message)
ProgressFn = Callable[[str, float, str], None]


def _noop(stage: str, progress: float, message: str) -> None:
    pass


def validate_video_url(url: str) -> str:
    url = (url or "").strip()
    if not url.startswith(("http://", "https://")) or " " in url:
        raise IngestError(
            "invalid_url",
            "That doesn't look like a valid link. Paste the full TikTok, Instagram Reel or YouTube Shorts URL (starting with https://).",
            400,
        )
    return url


def _structure(
    transcript: str,
    source: VideoSource,
    audio_path: Optional[str],
    video_path: Optional[str] = None,
) -> RecipeResponse:
    caption_text = source.caption_text()
    if not transcript and not caption_text and not audio_path and not video_path:
        raise IngestError(
            "no_content",
            "Nothing could be read from this video: no audio, captions or description were found.",
            422,
        )
    try:
        recipe = structure_recipe_from_transcript(
            transcript=transcript,
            video_title=source.title,
            audio_path=audio_path,
            caption_text=caption_text,
            video_path=video_path,
        )
    except ValueError as e:  # e.g. GEMINI_API_KEY missing
        raise IngestError("server_config", str(e), 500)
    except Exception as e:
        logger.error("Gemini structuring failed: %s", e, exc_info=True)
        raise IngestError(
            "ai_failed",
            "The AI service could not turn this video into a recipe right now. Please try again in a moment.",
            502,
        )

    if not recipe.ingredients or not recipe.instructions:
        raise IngestError(
            "no_recipe",
            "No recipe could be found in this video. It may not be a cooking video, or it has no spoken or written ingredients.",
            422,
        )
    return recipe


def ingest_from_link(url: str, progress: ProgressFn = _noop) -> RecipeResponse:
    url = validate_video_url(url)
    platform = detect_platform(url)
    source: Optional[VideoSource] = None
    try:
        progress("downloading", 0.1, f"Downloading audio and captions from {platform}...")
        source = download_video_source(url)

        progress("transcribing", 0.4, "Transcribing the spoken audio...")
        transcript = ""
        if source.audio_path and os.path.exists(source.audio_path):
            transcript = transcribe_audio_file(source.audio_path)
        logger.info("Transcript length: %d chars, caption length: %d chars", len(transcript), len(source.caption_text()))

        progress("structuring", 0.75, "Building the recipe with Gemini...")
        recipe = _structure(transcript, source, source.audio_path)
        recipe.video_url = url
        recipe.source_platform = platform
        progress("done", 1.0, "Recipe ready!")
        return recipe
    finally:
        if source:
            cleanup_files(source.temp_files)


def ingest_from_file(video_path: str, original_name: str, progress: ProgressFn = _noop) -> RecipeResponse:
    """Runs the same pipeline on an uploaded video file. The caller owns video_path cleanup."""
    audio_path = None
    try:
        progress("downloading", 0.1, "Extracting the audio track...")
        audio_path = extract_audio_from_file(video_path) or None
        source = VideoSource(
            audio_path=audio_path,
            title=os.path.splitext(os.path.basename(original_name))[0] or "Uploaded video",
        )

        progress("transcribing", 0.4, "Transcribing the spoken audio...")
        transcript = transcribe_audio_file(audio_path) if audio_path else ""

        progress("structuring", 0.75, "Reading the video and building the recipe with Gemini...")
        recipe = _structure(transcript, source, audio_path, video_path=video_path)
        recipe.video_url = ""
        recipe.source_platform = "Uploaded Video"
        progress("done", 1.0, "Recipe ready!")
        return recipe
    finally:
        cleanup_files([audio_path] if audio_path else [])


def run_link_job(job_id: str, url: str) -> None:
    def progress(stage: str, value: float, message: str) -> None:
        job_service.set_stage(job_id, stage, value, message)

    try:
        recipe = ingest_from_link(url, progress)
        job_service.finish_job(job_id, recipe)
    except IngestError as e:
        job_service.fail_job(job_id, e.code, e.message)
    except Exception as e:
        logger.error("Unexpected ingestion failure: %s", e, exc_info=True)
        job_service.fail_job(job_id, "internal", "Something went wrong while reading this video. Please try again.")


def run_upload_job(job_id: str, video_path: str, original_name: str) -> None:
    def progress(stage: str, value: float, message: str) -> None:
        job_service.set_stage(job_id, stage, value, message)

    try:
        recipe = ingest_from_file(video_path, original_name, progress)
        job_service.finish_job(job_id, recipe)
    except IngestError as e:
        job_service.fail_job(job_id, e.code, e.message)
    except Exception as e:
        logger.error("Unexpected upload ingestion failure: %s", e, exc_info=True)
        job_service.fail_job(job_id, "internal", "Something went wrong while reading this video. Please try again.")
    finally:
        cleanup_files([video_path])
