# ArchaeoFIX

ArchaeoFIX is a mobile-first graduation project for archaeological ceramic fragment tracking, field documentation, and AI-assisted matching.

## Repository Structure

```text
ArchaeoFIX/
  archaeofix-backend/   Django + DRF + PostgreSQL + pgvector + Celery
  archaeofix-mobile/    Planned Flutter mobile client
```

## Current Status

- `archaeofix-backend/` is scaffolded and runnable
- `archaeofix-mobile/` is reserved for the future Flutter app

## Backend Quick Start

```powershell
cd archaeofix-backend
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt
Copy-Item .env.example .env
docker compose up -d
python manage.py migrate
python manage.py runserver
celery -A config worker -l info
```

## Repository Rules

- Commit `.env.example`
- Do not commit `.env`
- Do not commit `.venv`, `media/`, `staticfiles/`, or generated build artifacts
