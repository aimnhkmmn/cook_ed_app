import os
import logging
import tempfile
import threading
import uuid
from fastapi import APIRouter, HTTPException, UploadFile, File
from app.models.schemas import (
    VideoIngestRequest, RecipeResponse, StockCheckRequest, StockCheckResponse,
    IngestJobCreated, IngestJobStatus,
)
from app.services import job_service
from app.services.errors import IngestError
from app.services.ingest_pipeline import (
    ingest_from_link, run_link_job, run_upload_job, validate_video_url,
)
from app.services.video_service import ALLOWED_UPLOAD_EXTENSIONS
from app.services.stock_service import check_stock_and_scale

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/api/recipe", tags=["Recipe Ingestion & Scaling"])

MAX_UPLOAD_BYTES = 100 * 1024 * 1024  # 100 MB


def _http_error(e: IngestError) -> HTTPException:
    # `detail` stays a plain string so clients reading error['detail'] work; the jobs API
    # additionally reports a machine-readable `error_code`.
    return HTTPException(status_code=e.status_code, detail=e.message)


@router.post("/ingest-video", response_model=RecipeResponse)
def ingest_video(request: VideoIngestRequest):
    """
    Synchronous video-link ingestion (kept for simple clients and testing).
    The mobile app uses the /jobs endpoints below so it can show real progress.
    Declared as a plain `def` so FastAPI runs the blocking download/transcribe work in a thread
    pool instead of freezing the event loop.
    """
    try:
        return ingest_from_link(request.url)
    except IngestError as e:
        raise _http_error(e)
    except Exception as e:
        logger.error("Error in video ingestion: %s", e, exc_info=True)
        raise HTTPException(status_code=500, detail="Something went wrong while reading this video. Please try again.")


@router.post("/jobs", response_model=IngestJobCreated)
def start_link_job(request: VideoIngestRequest):
    """Starts a background ingestion of a video link and returns a job id to poll."""
    try:
        url = validate_video_url(request.url)
    except IngestError as e:
        raise _http_error(e)
    job_id = job_service.create_job()
    threading.Thread(target=run_link_job, args=(job_id, url), daemon=True).start()
    return IngestJobCreated(job_id=job_id)


@router.post("/jobs/upload", response_model=IngestJobCreated)
async def start_upload_job(file: UploadFile = File(...)):
    """Starts a background ingestion of an uploaded video file and returns a job id to poll."""
    name = file.filename or "video.mp4"
    ext = os.path.splitext(name)[1].lower()
    if ext not in ALLOWED_UPLOAD_EXTENSIONS:
        raise HTTPException(
            status_code=415,
            detail="Unsupported file type. Upload an MP4, MOV, M4V, WebM, MKV, AVI or 3GP video.",
        )

    path = os.path.join(tempfile.gettempdir(), f"cooked_upload_{uuid.uuid4().hex[:8]}{ext}")
    size = 0
    try:
        with open(path, "wb") as out:
            while True:
                chunk = await file.read(1024 * 1024)
                if not chunk:
                    break
                size += len(chunk)
                if size > MAX_UPLOAD_BYTES:
                    raise HTTPException(
                        status_code=413,
                        detail=f"That video is larger than {MAX_UPLOAD_BYTES // (1024 * 1024)} MB. Trim or compress it and try again.",
                    )
                out.write(chunk)
    except Exception:
        if os.path.exists(path):
            os.remove(path)
        raise

    if size == 0:
        os.remove(path)
        raise HTTPException(status_code=400, detail="The uploaded file is empty.")

    job_id = job_service.create_job()
    threading.Thread(target=run_upload_job, args=(job_id, path, name), daemon=True).start()
    return IngestJobCreated(job_id=job_id)


@router.get("/jobs/{job_id}", response_model=IngestJobStatus)
def get_job_status(job_id: str):
    job = job_service.get_job(job_id)
    if job is None:
        raise HTTPException(status_code=404, detail="Unknown or expired ingestion job. Please start again.")
    return job

@router.post("/scale-check", response_model=StockCheckResponse)
async def scale_and_check_stock(request: StockCheckRequest):
    """
    Portion Scaling & Stock Checking Module:
    Dynamically recalculates ingredient proportions based on target servings (pax)
    and cross-references them against active pantry records, tagging each with
    visual status badges: adequate (\u2713), insufficient (!), or missing (\u00d7).
    """
    try:
        result = check_stock_and_scale(
            recipe_servings=request.recipe_servings,
            target_servings=request.target_servings,
            ingredients=request.ingredients,
            pantry_items=request.pantry_items
        )
        return result
    except Exception as e:
        logger.error(f"Error in portion scale check: {str(e)}")
        raise HTTPException(status_code=500, detail=f"Stock check failed: {str(e)}")
