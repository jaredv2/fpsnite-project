@echo off "Starting Backend..."
start cmd /k "cd Backend"
start cmd /k ".venv/scripts/activate && uvicorn app.main:app --host 0.0.0.0 --port 8000"