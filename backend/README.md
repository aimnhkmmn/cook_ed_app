# Cook-Ed Backend & AI Pipeline (Python FastAPI)

This is the backend service for **Cook-Ed**, handling video recipe ingestion, Whisper speech-to-text, Gemini Flash multimodal OCR/NLP, portion scaling calculations, and pantry synchronization.

## 🚀 Key Features

1. **Video Recipe Ingestion**:
   - Accepts public links from **TikTok, Instagram Reels, and YouTube Shorts**, or an **uploaded video file** (MP4, MOV, M4V, WebM, MKV, AVI, 3GP; up to 100 MB).
   - Downloads audio tracks with `yt-dlp` (uploads use `ffmpeg`).
   - Also reads the post caption and subtitles, and for uploads the on-screen text, because many videos show quantities as text only.
   - Transcribes audio using **OpenAI Whisper** (Local/Base model).
   - Formats transcription into standardized ingredients (amounts, units, categories) and step-by-step instructions with **Gemini 2.0 Flash / 1.5 Flash**.

2. **Receipt OCR & Itemization**:
   - Takes store receipt photos.
   - Extracts item names, quantities, units, and categories in a single pass with **Gemini Flash**.

3. **Portion Scaling & Stock Reconciliation**:
   - Scales ingredients dynamically according to target diner count (pax).
   - Matches ingredients against the user's pantry in Supabase.
   - Computes status badges: `adequate` (✓), `insufficient` (!), or `missing` (✗).

4. **Meal Confirmation & Stock Deduction**:
   - Triggers atomic deduction of used items from Supabase PostgreSQL inventory.

---

## 🛠️ Setup Instructions (fresh Windows laptop)

Anyone who runs the backend, including a teammate or presenter on their own laptop, must do **every** step below on **that** laptop. Nothing is shared between computers except the code from Git.

### 1. Install the prerequisites
| Tool | Why | How |
| --- | --- | --- |
| **Python 3.10+** | runs the backend | [python.org](https://www.python.org/downloads/). Tick **"Add python.exe to PATH"** in the installer. Check: `python --version` |
| **FFmpeg** | `yt-dlp` needs it to turn downloaded video into audio, and **video uploads** need it to extract the audio. Without it, link and upload ingestion both fail with an "FFmpeg is not installed" error. | See below |
| **Git** | get the code | [git-scm.com](https://git-scm.com/) |

**Install FFmpeg (every laptop that runs the backend):**
```powershell
winget install --id Gyan.FFmpeg -e
```
Then **close and reopen your terminal (and VS Code / Android Studio / any IDE)**, because an already-open window does not see the new PATH. Verify:
```powershell
ffmpeg -version
```
It must print a version number. If it says `'ffmpeg' is not recognized`:
1. Download the "release essentials" zip from [gyan.dev/ffmpeg/builds](https://www.gyan.dev/ffmpeg/builds/) and unzip it, for example to `C:\ffmpeg`.
2. Add `C:\ffmpeg\bin` to PATH: Start menu → "Edit the system environment variables" → *Environment Variables* → select `Path` under *User variables* → *Edit* → *New* → paste the `bin` folder path → OK.
3. Close and reopen the terminal, then run `ffmpeg -version` again.

### 2. Create and activate a virtual environment
Run this inside the `backend` folder:
```powershell
cd backend
python -m venv .venv
.venv\Scripts\activate
```
Your prompt should now start with `(.venv)`. Do this in every new terminal before running the server. Do **not** copy a `.venv` folder from another computer; always create your own.

> **PowerShell says "running scripts is disabled"?** Use Command Prompt (`cmd`) instead, or run `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` first and then `.venv\Scripts\activate` again.

### 3. Install dependencies
```powershell
pip install -r requirements.txt
pip install -r requirements-dev.txt   # only needed to run the tests
```
**Optional: local Whisper.** It is not in `requirements.txt` because it is a very large download (PyTorch, several GB). If it is not installed, the backend automatically sends the audio to Gemini instead, and the recipe still works. Install it only if you want free offline transcription: `pip install openai-whisper`.

### 4. Create `backend/.env`
Copy the example and fill in your key:
```powershell
copy .env.example .env
notepad .env
```
```env
GEMINI_API_KEY=your_gemini_api_key_here
GEMINI_MODEL=gemini-2.0-flash
WHISPER_MODEL=base
```
- Get a free `GEMINI_API_KEY` from [Google AI Studio](https://aistudio.google.com/).
- The file must be named exactly `.env` (not `.env.txt`) and live in `backend/`, next to `run.py`.
- Video ingestion only needs `GEMINI_API_KEY`. The `SUPABASE_*` values are not used by Module 2, so do not hand out the service-role key.
- **Keep `.env` out of Git.** `.gitignore` already ignores `.env`, `*.env` and `.venv/`. Before every commit, check `git status` and make sure no `.env` file or key appears. Only `.env.example` (with no real values) belongs in Git. If a key was ever pasted in a chat or committed, regenerate it.
- `start.bat` will create `.env` from `backend.env` or `.env.example` if one is missing, but you still have to put your key in.

### 5. Run the server
```powershell
python run.py
```
Or double-click `start.bat` (it activates `.venv` for you, so complete steps 2 and 3 first).
Leave this window open. When it prints `Uvicorn running on http://0.0.0.0:8000`, open **`http://localhost:8000/docs`** to check it works.

### 6. Connect the Flutter app
The app must know where the backend is: **Settings → Backend URL**.
| App runs on | Backend URL |
| --- | --- |
| Android emulator (default) | `http://10.0.2.2:8000` |
| Chrome / Windows desktop app | `http://localhost:8000` |
| A real phone | `http://<your-laptop-IP>:8000` (run `ipconfig`; phone and laptop must be on the same Wi-Fi) |

The first time the server starts, Windows may ask to allow Python through the firewall. Click **Allow** (needed for a real phone).

### Troubleshooting
| Symptom | Fix |
| --- | --- |
| `'ffmpeg' is not recognized` or "FFmpeg is not installed" in the app | Install FFmpeg (step 1), **restart the terminal/IDE**, then check `ffmpeg -version` |
| `'python' is not recognized` | Reinstall Python with "Add to PATH" ticked, or use `py` instead of `python` |
| "GEMINI_API_KEY is not configured" / AI service error | Check `backend/.env` exists, is named exactly `.env`, and holds your key. Restart the server after editing |
| App says "Cannot reach the Cook-Ed server" | Server not running, or wrong Backend URL (step 6) |
| A link that used to work now fails | Update the downloader: `pip install -U yt-dlp`. Sites change often |
| Link says private or needs a login | Use **Upload a video instead** |
| Errors about the rate or quota of Gemini | Wait a minute and retry (free tier limits) |
| Port 8000 already in use | Close the other server, or stop the old terminal still running `run.py` |

> Note: `run.py` always uses port 8000. The `PORT` value in `.env` is not read by `run.py`.

---

## Video ingestion API (used by the app)

Reading a video takes a while, so the app starts a background job and polls it for real progress.

| Method | Path | Purpose |
| --- | --- | --- |
| `POST` | `/api/recipe/jobs` | Body `{"url": "..."}`. Returns `{"job_id": "..."}` |
| `POST` | `/api/recipe/jobs/upload` | Multipart field `file`. Returns `{"job_id": "..."}` |
| `GET` | `/api/recipe/jobs/{job_id}` | `state` (`queued`/`running`/`done`/`error`), `stage`, `progress` (0-1), `message`, and `recipe` or `error` + `error_code` |
| `POST` | `/api/recipe/ingest-video` | Same as the link job but waits and returns the recipe directly (handy for testing in `/docs`) |

The returned recipe has a generated UUID `id`. Nothing is stored on the server: the app shows the recipe for review and then saves it to Supabase.

Error codes: `invalid_url`, `private_video`, `video_unavailable`, `unsupported_url`, `rate_limited`, `network`, `download_failed`, `bad_video_file`, `no_recipe`, `ai_failed`, `ffmpeg_missing`.
Jobs are kept in memory for one hour, so run a single server process (the default `python run.py`).

## Tests

```bash
pip install -r requirements.txt -r requirements-dev.txt
python -m pytest
```
The tests need FFmpeg on PATH. They fake the network and Gemini, so they run offline and use no API quota.