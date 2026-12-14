import logging
import mimetypes
from fastapi import APIRouter, File, UploadFile, HTTPException
from app.models.schemas import ReceiptScanResponse
from app.services.gemini_service import parse_receipt_image

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/api/receipt", tags=["Receipt OCR & NLP"])

def _resolve_image_mime_type(file: UploadFile) -> str:
    content_type = (file.content_type or "").lower()
    if content_type.startswith("image/"):
        return content_type
    if content_type in ("", "application/octet-stream") and file.filename:
        guessed, _ = mimetypes.guess_type(file.filename)
        if guessed and guessed.startswith("image/"):
            return guessed
    return ""

@router.post("/scan", response_model=ReceiptScanResponse)
async def scan_receipt(file: UploadFile = File(...)):
    """
    Account & Pantry Management Module:
    Extracts purchased grocery items and counts directly from a physical store receipt photo
    using Gemini Flash multimodal OCR & NLP.
    """
    mime_type = _resolve_image_mime_type(file)
    if not mime_type:
        raise HTTPException(status_code=400, detail="Uploaded file must be an image (JPEG, PNG, WEBP).")

    try:
        image_bytes = await file.read()
        logger.info(f"Processing receipt image of size: {len(image_bytes)} bytes, content_type: {mime_type}")

        parsed_data = parse_receipt_image(image_bytes=image_bytes, mime_type=mime_type)
        return parsed_data

    except Exception as e:
        logger.error(f"Receipt scanning failed: {str(e)}", exc_info=True)
        raise HTTPException(status_code=500, detail=f"Failed to parse receipt: {str(e)}")
