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
psql -U postgres -c "CREATE DATABASE archaeofix;"
```

Run migrations and create an admin user:

```powershell
python manage.py makemigrations accounts fieldwork ceramics matching
python manage.py migrate
python manage.py createsuperuser
```

`apps/matching/migrations/0001_initial.py` enables the PostgreSQL `vector` extension automatically during migration.

## Run

Start the Django API:

```powershell
python manage.py runserver
```

Start the Celery worker in a second terminal:

```powershell
celery -A config worker -l info
```

On Windows this project defaults to `solo` with concurrency `1` to avoid the `prefork` worker failures that are common on that platform. For Linux-based environments you can switch back to `prefork` with environment variables.

## Main API Areas

- `POST /api/v1/auth/login/`
- `POST /api/v1/auth/refresh/`
- `GET /api/v1/auth/me/`
- `CRUD /api/v1/fieldwork/sites/`
- `CRUD /api/v1/fieldwork/find-spots/`
- `CRUD /api/v1/fieldwork/qr-tags/`
- `CRUD /api/v1/ceramics/fragments/`
- `CRUD /api/v1/ceramics/fragment-images/`
- `POST /api/v1/matching/fragments/<uuid:fragment_id>/generate-embedding/`
- `GET /api/v1/matching/fragments/<uuid:fragment_id>/suggestions/`

## Basic Role Rules

- All authenticated users can read the API resources
- `admin` and `archaeologist` can create, update, and delete excavation reference data
- `field_staff` can create and update fragment records and fragment images
- `DELETE` operations for fragment resources are limited to `admin` and `archaeologist`

## Notes

- The Celery task for embedding generation is intentionally a placeholder.
- OpenCV and PyTorch integration should be added inside `apps/matching/tasks.py`.
- `FragmentEmbedding` is already modeled with pgvector storage and similarity-query helpers.
- Celery does not officially support Windows; this scaffold uses a safe local-development configuration there. Source: https://docs.celeryq.dev/en/v5.5.1/getting-started/introduction.html and https://docs.celeryq.dev/en/main/userguide/configuration.html
