import os
import subprocess
import time

import pytest
from fastapi.testclient import TestClient

from app.main import app
from app.models.schemas import IngredientItem, InstructionStep, RecipeResponse
from app.routers import recipe_router
from app.services import ingest_pipeline, job_service
from app.services.errors import IngestError
from app.services.video_service import (
    VideoSource,
    _vtt_to_text,
    friendly_download_error,
)

client = TestClient(app)


def _recipe(**kw) -> RecipeResponse:
    base = dict(
        title="Garlic Noodles",
        ingredients=[IngredientItem(name="Garlic", amount=4, unit="cloves", category="Produce")],
        instructions=[InstructionStep(step_number=1, instruction="Fry garlic.")],
    )
    base.update(kw)
    return RecipeResponse(**base)


def _wait(job_id: str, timeout: float = 10.0) -> dict:
    deadline = time.time() + timeout
    while time.time() < deadline:
        data = client.get(f"/api/recipe/jobs/{job_id}").json()
        if data["state"] in ("done", "error"):
            return data
        time.sleep(0.05)
    raise AssertionError("job did not finish")


@pytest.fixture
def fake_pipeline(monkeypatch):
    """Replaces network/AI/audio work so the HTTP + job plumbing can be tested offline."""
    def fake_download(url):
        return VideoSource(audio_path=None, title="t", description="2 eggs, 100 g flour")
    monkeypatch.setattr(ingest_pipeline, "download_video_source", fake_download)
    monkeypatch.setattr(ingest_pipeline, "structure_recipe_from_transcript", lambda **kw: _recipe())
    monkeypatch.setattr(ingest_pipeline, "transcribe_audio_file", lambda p: "")


# --- Recipe model ---
def test_recipe_response_always_has_uuid_id():
    a, b = _recipe(), _recipe()
    assert len(a.id) == 36 and a.id != b.id


# --- Link ingestion ---
def test_link_job_returns_recipe_with_id_and_platform(fake_pipeline):
    r = client.post("/api/recipe/jobs", json={"url": "https://www.tiktok.com/@x/video/1"})
    assert r.status_code == 200
    data = _wait(r.json()["job_id"])
    assert data["state"] == "done" and data["progress"] == 1.0
    assert data["recipe"]["id"]
    assert data["recipe"]["source_platform"] == "TikTok"
    assert data["recipe"]["video_url"] == "https://www.tiktok.com/@x/video/1"


def test_sync_endpoint_still_works(fake_pipeline):
    r = client.post("/api/recipe/ingest-video", json={"url": "https://youtu.be/abc"})
    assert r.status_code == 200
    assert r.json()["source_platform"] == "YouTube Shorts"


@pytest.mark.parametrize("bad", ["", "not a url", "ftp://x.com/a", "https://a.com/ b"])
def test_invalid_url_is_400_with_clear_message(bad):
    r = client.post("/api/recipe/jobs", json={"url": bad})
    assert r.status_code == 400
    assert "valid link" in r.json()["detail"]


def test_private_link_error_surfaces_in_job(monkeypatch):
    def boom(url):
        raise friendly_download_error("ERROR: [TikTok] Private video. Login required", "TikTok")
    monkeypatch.setattr(ingest_pipeline, "download_video_source", boom)
    r = client.post("/api/recipe/jobs", json={"url": "https://www.tiktok.com/@x/video/1"})
    data = _wait(r.json()["job_id"])
    assert data["state"] == "error"
    assert data["error_code"] == "private_video"
    assert "private" in data["error"].lower()
    assert data["recipe"] is None


def test_non_cooking_video_gives_no_recipe_error(monkeypatch, fake_pipeline):
    monkeypatch.setattr(ingest_pipeline, "structure_recipe_from_transcript",
                        lambda **kw: _recipe(ingredients=[], instructions=[]))
    r = client.post("/api/recipe/jobs", json={"url": "https://youtu.be/abc"})
    data = _wait(r.json()["job_id"])
    assert data["state"] == "error" and data["error_code"] == "no_recipe"


def test_gemini_failure_is_reported_as_ai_failed(monkeypatch, fake_pipeline):
    def boom(**kw):
        raise RuntimeError("quota exceeded")
    monkeypatch.setattr(ingest_pipeline, "structure_recipe_from_transcript", boom)
    r = client.post("/api/recipe/ingest-video", json={"url": "https://youtu.be/abc"})
    assert r.status_code == 502
    assert "quota" not in r.json()["detail"]  # no raw provider errors leaked to users


def test_unknown_job_is_404():
    assert client.get("/api/recipe/jobs/nope").status_code == 404


def test_progress_callbacks_are_ordered(fake_pipeline):
    seen = []
    ingest_pipeline.ingest_from_link("https://youtu.be/abc", lambda s, p, m: seen.append((s, p)))
    assert [s for s, _ in seen] == ["downloading", "transcribing", "structuring", "done"]
    assert [p for _, p in seen] == sorted(p for _, p in seen)


# --- Error mapping ---
@pytest.mark.parametrize("raw,code", [
    ("Private video. Sign in if you've been granted access", "private_video"),
    ("Video unavailable. This video has been removed", "video_unavailable"),
    ("Unsupported URL: https://example.com", "unsupported_url"),
    ("HTTP Error 429: Too Many Requests", "rate_limited"),
    ("ffprobe and ffmpeg not found", "ffmpeg_missing"),
    ("something weird", "download_failed"),
])
def test_friendly_download_errors(raw, code):
    assert friendly_download_error(raw, "TikTok").code == code


# --- Captions ---
def test_vtt_to_text_strips_timing_and_duplicates():
    vtt = """WEBVTT
Kind: captions
Language: en

00:00:00.000 --> 00:00:02.000
2 cups <c>flour</c>

00:00:02.000 --> 00:00:04.000
2 cups flour
add 1 tsp salt
"""
    assert _vtt_to_text(vtt) == "2 cups flour add 1 tsp salt"


def test_caption_text_is_capped_and_labelled():
    src = VideoSource(audio_path=None, title="t", description="x" * 9000, captions="hello")
    text = src.caption_text()
    assert text.startswith("Post caption") and len(text) <= 6000


# --- Upload ---
@pytest.fixture(scope="module")
def tiny_mp4(tmp_path_factory):
    path = tmp_path_factory.mktemp("vid") / "clip.mp4"
    subprocess.run(
        ["ffmpeg", "-y", "-f", "lavfi", "-i", "sine=frequency=440:duration=1",
         "-f", "lavfi", "-i", "color=c=blue:s=64x64:d=1", "-shortest", str(path)],
        check=True, capture_output=True,
    )
    return path


def test_upload_produces_recipe(tiny_mp4, monkeypatch, fake_pipeline):
    seen = {}
    def fake_structure(**kw):
        seen.update(kw)
        return _recipe()
    monkeypatch.setattr(ingest_pipeline, "structure_recipe_from_transcript", fake_structure)
    with open(tiny_mp4, "rb") as f:
        r = client.post("/api/recipe/jobs/upload", files={"file": ("clip.mp4", f, "video/mp4")})
    assert r.status_code == 200
    data = _wait(r.json()["job_id"])
    assert data["state"] == "done"
    assert data["recipe"]["source_platform"] == "Uploaded Video"
    assert seen["audio_path"] and seen["video_path"]  # audio extracted and video passed for on-screen text
    # temp files are cleaned up
    assert not os.path.exists(seen["video_path"]) and not os.path.exists(seen["audio_path"])


def test_upload_rejects_wrong_extension():
    r = client.post("/api/recipe/jobs/upload", files={"file": ("a.txt", b"hi", "text/plain")})
    assert r.status_code == 415


def test_upload_rejects_empty_file():
    r = client.post("/api/recipe/jobs/upload", files={"file": ("a.mp4", b"", "video/mp4")})
    assert r.status_code == 400


def test_upload_rejects_oversize(monkeypatch):
    monkeypatch.setattr(recipe_router, "MAX_UPLOAD_BYTES", 1024)
    r = client.post("/api/recipe/jobs/upload", files={"file": ("a.mp4", b"x" * 4096, "video/mp4")})
    assert r.status_code == 413


def test_corrupt_video_gives_clear_error():
    r = client.post("/api/recipe/jobs/upload", files={"file": ("a.mp4", b"not really a video" * 50, "video/mp4")})
    data = _wait(r.json()["job_id"])
    assert data["state"] == "error" and data["error_code"] == "bad_video_file"


def test_job_store_expires_old_jobs(monkeypatch):
    jid = job_service.create_job()
    job_service._jobs[jid]["updated"] -= job_service.JOB_TTL_SECONDS + 5
    job_service.create_job()  # triggers purge
    assert job_service.get_job(jid) is None
