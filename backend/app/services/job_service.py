import threading
import time
import uuid
from typing import Dict, Optional

from app.models.schemas import IngestJobStatus, RecipeResponse

JOB_TTL_SECONDS = 60 * 60  # finished jobs are kept for an hour so the app can still fetch them

_jobs: Dict[str, dict] = {}
_lock = threading.Lock()


def create_job() -> str:
    job_id = uuid.uuid4().hex
    with _lock:
        _purge_expired()
        _jobs[job_id] = {
            "state": "queued",
            "stage": "queued",
            "progress": 0.0,
            "message": "Waiting to start...",
            "recipe": None,
            "error_code": None,
            "error": None,
            "updated": time.time(),
        }
    return job_id


def update_job(job_id: str, **fields) -> None:
    with _lock:
        job = _jobs.get(job_id)
        if job is not None:
            job.update(fields)
            job["updated"] = time.time()


def set_stage(job_id: str, stage: str, progress: float, message: str) -> None:
    update_job(job_id, state="running", stage=stage, progress=progress, message=message)


def finish_job(job_id: str, recipe: RecipeResponse) -> None:
    update_job(job_id, state="done", stage="done", progress=1.0, message="Recipe ready!", recipe=recipe)


def fail_job(job_id: str, code: str, message: str) -> None:
    update_job(job_id, state="error", error_code=code, error=message, message=message)


def get_job(job_id: str) -> Optional[IngestJobStatus]:
    with _lock:
        job = _jobs.get(job_id)
        if job is None:
            return None
        return IngestJobStatus(job_id=job_id, **{k: v for k, v in job.items() if k != "updated"})


def _purge_expired() -> None:
    cutoff = time.time() - JOB_TTL_SECONDS
    for jid in [j for j, v in _jobs.items() if v["updated"] < cutoff]:
        _jobs.pop(jid, None)
