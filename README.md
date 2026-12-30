# ArchaeoFIX

**A mobile field notebook and a computer vision tool for matching broken pottery.**

Two pottery fragments turn up in different excavation units. Could they belong to the same vessel? ArchaeoFIX keeps each fragment’s photos, field notes and find location together, then compares broken edges to suggest possible joins. An archaeologist reviews the evidence and records the decision.

[Try the matcher](#try-the-matcher) · [Run the full app](#run-the-full-app) · [Explore the code](#explore-the-code)

![A ceramic sherd on cloth, its black-and-white mask and the detected outline over the original photograph](docs/fragment-segmentation.jpg)

*Left to right — a [sample photograph](archaeofix-backend/archaeofixAI/data/raw/WhatsApp%20Image%202026-04-25%20at%2014.18.30.jpeg), the foreground mask and the contour overlay produced by ArchaeoFIX.*

## From excavation to expert review

| Who | What they do |
| --- | --- |
| **Site supervisor** | Set up excavation units, assign field staff and manage site access. |
| **Field recorder** | Scan a location QR code or choose a find spot, add photos and a field note, then save a draft or submit it for review. |
| **Expert archaeologist** | Compare a suggested pair or select another fragment manually. Approve the join, reject it or request another review. |

When a recorder submits a fragment, Django queues a Celery task after the database transaction commits. The worker compares primary photos from the same site. OpenCV separates each fragment from the background and traces its outline. The matcher then aligns possible break edges and measures **how much of the edges touch, how wide the gaps are and where the two shapes overlap**.

A close fit in a 2D image is a reason to inspect a pair. It cannot establish that the pieces came from the same vessel. ArchaeoFIX stores the review history alongside the candidate so another specialist can revisit the decision.

## Try the matcher

You can run the image pipeline on six [included photos](archaeofix-backend/archaeofixAI/data/raw) with Python 3.10+ and a virtual environment. This path needs no database, phone or running API.

```bash
git clone https://github.com/melowies/ArchaeoFIX.git
cd ArchaeoFIX/archaeofix-backend/archaeofixAI
python -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python run_pipeline.py --input data/raw --output outputs --max-records 6
python run_matching.py --outputs outputs --matches-output outputs/matches --workers 1
```

In Windows PowerShell, replace `source .venv/bin/activate` with `.\.venv\Scripts\Activate.ps1`.

Open a file ending in `_qc.png` under `outputs/overlays/` to inspect the segmentation. Then open `outputs/matches/fragment_matches.json` for ranked pairs and their measurements. The corresponding preview images are in the same folder as the JSON file.

### Reading a candidate

In a sample run, six photos produced 15 pairwise comparisons. The example below shows the sherd pictured above alongside a [second fragment](archaeofix-backend/archaeofixAI/data/raw/WhatsApp%20Image%202026-04-25%20at%2014.18.30a.jpeg). The image IDs are shortened to `30` and `30a` for readability.

![The matcher rotates fragment 30a against fragment 30. A magnified view shows the proposed join in yellow and the sampled points along both edges.](docs/edge-comparison.jpg)

The proposed join looks close at first glance. Zoom in and the gap varies from point to point. In this example the mean gap is **4.4 pixels** and the widest gap is **14.4 pixels**. The matcher labels the pair `review_candidate`, leaving the decision to the archaeologist.

## Run the full app

Use Python 3.10+, Docker Compose and a Flutter SDK with Dart `^3.11.1`. Start each terminal in the repository root. Use a fresh local database for the demo. The setup commands use Bash.

### 1. Load demo records and start the API

```bash
cd archaeofix-backend
python -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
cp .env.example .env
docker compose up -d
until docker compose exec -T db pg_isready -h 127.0.0.1 -U postgres; do sleep 2; done
python manage.py migrate
python manage.py import_raw_fragment_matches --max-fragments 12
python manage.py runserver
```

Compose starts PostgreSQL with pgvector on port `5433` and Redis on `6379`. The readiness check waits for PostgreSQL before running migrations. The importer creates demo sites and users, processes the photos and prints the expert logins. Use these accounts only for local development.

Check [API health](http://127.0.0.1:8000/api/v1/health/). The response should include `"status": "ok"`.

### 2. Start the worker in a second terminal

```bash
cd archaeofix-backend
source .venv/bin/activate
celery -A config worker -l info
```

Keep the worker running to process new photo uploads and review submissions.

### 3. Launch the Android emulator and run Flutter

```bash
cd archaeofix_mobile
cp .env.example .env
flutter pub get
flutter run
```

The example configuration uses `http://10.0.2.2:8000/api/v1` to reach Django from the Android emulator. For a physical device, follow the [mobile network setup](archaeofix_mobile/README.md#environment-setup).

**Try a review.** Sign in with an expert account printed by the importer. Open the review queue, select a fragment and compare it with a candidate. Request another review, reopen the case and check its decision history.

## Explore the code

| Component | Entry points |
| --- | --- |
| Flutter client | [Screens and state](archaeofix_mobile/lib/features) · [Routing](archaeofix_mobile/lib/app/router) · [Tests](archaeofix_mobile/test) |
| Django REST API | [Routes](archaeofix-backend/apps/api/urls.py) · [Field submissions](archaeofix-backend/apps/api/field_staff_views.py) · [Expert decisions](archaeofix-backend/apps/api/expert_views.py) |
| Image processing | [Segmentation](archaeofix-backend/archaeofixAI/archaeofix_segmentation/segmentation.py) · [Edge matching](archaeofix-backend/archaeofixAI/archaeofix_segmentation/matching.py) |
| Background jobs and storage | [Celery tasks](archaeofix-backend/apps/matching/tasks.py) · [Matching service](archaeofix-backend/apps/matching/services.py) · [Review models](archaeofix-backend/apps/matching/models.py) |

The current matcher uses contour geometry. The database supports vector storage, but the embedding generation task is still a placeholder.

### Tests

Run `python manage.py test` from `archaeofix-backend/` with the backend environment active and PostgreSQL running. Run `flutter test` from `archaeofix_mobile/`.

Keep local `.env` files, virtual environments, uploaded media and generated outputs out of version control. The repository includes example configuration files for both services.
