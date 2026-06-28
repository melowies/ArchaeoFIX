# ArchaeoFIX Backend

Production-oriented Django backend scaffold for archaeological ceramic fragment tracking, field documentation, and future AI-assisted matching.

## Stack

- Python
- Django + Django REST Framework
- PostgreSQL
- pgvector
- Celery + Redis
- JWT authentication for mobile clients

## Local Assumptions

- PostgreSQL is running on `127.0.0.1:5433`
- Redis is running on `127.0.0.1:6379`
- A database named `archaeofix` exists
- If you use the included `docker-compose.yml`, PostgreSQL is exposed on `127.0.0.1:5433` with credentials `postgres/postgres`
- On Windows, Celery local development uses the `solo` worker pool by default
- Static and media files are stored locally during development

## Setup

```powershell
cd archaeofix-backend
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt
Copy-Item .env.example .env
```

Create the PostgreSQL database:

```powershell
psql -h 127.0.0.1 -p 5433 -U postgres -c "CREATE DATABASE archaeofix;"
```

Run migrations and create an admin user:

```powershell
python manage.py makemigrations accounts fieldwork ceramics matching
python manage.py migrate
python manage.py createsuperuser
```

`apps/matching/migrations/0001_initial.py` enables the PostgreSQL `vector` extension automatically during migration.

## Raw Fragment Matching Demo Import

To exercise the full expert-review flow from real raw photos:

```powershell
python manage.py migrate
python manage.py import_raw_fragment_matches
```

The command reads `archaeofixAI/data/raw/`, creates or reuses the three
canonical demo sites (`GORDION-2026-NORTH`, `CATALHOYUK-2026-EAST`, and
`HATTUSA-2026-SURVEY`) with at least five active units per site plus a few
review/archive examples, distributes imported fragment photos across those
sites/units, runs segmentation and pair matching, and stores the resulting match
candidates, merge/reconstruction scores, confidence values, pipeline status,
and preview overlays in the database.

Demo expert logins:

```text
expert.1@archaeofix.org / ArchaeoFix-Expert1
expert.2@archaeofix.org / ArchaeoFix-Expert1
expert.3@archaeofix.org / ArchaeoFix-Expert1
expert.4@archaeofix.org / ArchaeoFix-Expert1
```

The raw-photo importer reuses the canonical rich-demo accounts and adds
cross-site memberships for role-switch testing. It no longer creates an
`ai.demo.*` login or separate `AI-DEMO-*` excavation sites; older AI-only demo
sites are retired into the canonical site records when the importer runs.

Useful development variants:

```powershell
python manage.py import_raw_fragment_matches --max-fragments 12
python manage.py import_raw_fragment_matches --skip-pipeline
python manage.py import_raw_fragment_matches --top-matches 180
python manage.py import_raw_fragment_matches --top-k-per-fragment 40
python manage.py import_raw_fragment_matches --no-grabcut --workers 1
```

The default import keeps up to 120 AI match recommendations and considers up to
30 prefiltered partner pairs per fragment, so the expert flow has a wider set of
candidate links to review.

See `archaeofixAI/README.md` for the standalone pipeline commands and output
locations.

## Run

Start the Django API:

```powershell
python manage.py runserver
```

For a physical phone on the same Wi-Fi, expose the dev server on your LAN and
add your computer's IPv4 address to `DJANGO_ALLOWED_HOSTS` in `.env`:

```powershell
python manage.py runserver 0.0.0.0:8000
```

Start the Celery worker in a second terminal:

```powershell
celery -A config worker -l info
```

On Windows this project defaults to `solo` with concurrency `1` to avoid the `prefork` worker failures that are common on that platform. For Linux-based environments you can switch back to `prefork` with environment variables.

## Main API Areas

- `POST /api/v1/auth/signup/`
- `POST /api/v1/auth/login/`
- `POST /api/v1/auth/refresh/`
- `GET /api/v1/auth/me/`
- `CRUD /api/v1/auth/roles/`
- `CRUD /api/v1/auth/site-memberships/`
- `CRUD /api/v1/fieldwork/sites/`
- `CRUD /api/v1/fieldwork/teams/`
- `CRUD /api/v1/fieldwork/work-units/`
- `CRUD /api/v1/fieldwork/work-unit-assignments/`
- `CRUD /api/v1/fieldwork/find-spots/`
- `CRUD /api/v1/ceramics/fragments/`
- `CRUD /api/v1/ceramics/fragment-images/`
- `CRUD /api/v1/matching/fragment-embeddings/`
- `CRUD /api/v1/matching/ai-match-candidates/`
- `CRUD /api/v1/matching/expert-reviews/`
- `CRUD /api/v1/matching/manual-matches/`

## Basic Role Rules

- All authenticated users can read the API resources
- Users with active site memberships in `EXPERT_ARCHAEOLOGIST` or `SUPERVISOR` roles (and superusers) can create, update, and delete reference and matching resources
- Non-manager users can create and update only their own fragment resources
- `DELETE` operations for fragment resources are limited to reference managers

## Notes

- The Celery task for embedding generation is intentionally a placeholder.
- OpenCV and PyTorch integration should be added inside `apps/matching/tasks.py`.
- `FragmentEmbedding` is already modeled with pgvector storage and similarity-query helpers.
- Celery does not officially support Windows; this scaffold uses a safe local-development configuration there. Source: https://docs.celeryq.dev/en/v5.5.1/getting-started/introduction.html and https://docs.celeryq.dev/en/main/userguide/configuration.html
