# ArchaeoFIX AI Import And Matching

This folder contains the local development pipeline used to turn raw ceramic
fragment photos into database-backed expert review candidates.

## Input

Put raw fragment photos in:

```powershell
archaeofix-backend\archaeofixAI\data\raw
```

Supported image types are `.jpg`, `.jpeg`, `.png`, and `.webp`.

## End-To-End Database Import

From `archaeofix-backend`, install requirements, migrate, then run:

```powershell
python manage.py migrate
python manage.py import_raw_fragment_matches
```

The command is development/demo scoped. It creates or reuses records whose codes
begin with `AI-DEMO`, imports each raw photo as a real `CeramicFragment` and
`FragmentImage`, distributes them through demo sites, units, contexts/loci, and
find spots, runs segmentation and pair matching, then saves directional
`AIMatchCandidate` rows for the expert mobile flow.

It reuses the regular rich-demo logins (`kerem.aydin@archaeofix.org`,
`nazli.tuncer@archaeofix.org`, `murat.ergin@archaeofix.org`, and
`selda.karaca@archaeofix.org`) for expert review instead of creating an
AI-only credential.

It is idempotent: rerunning it reuses the same demo sites, locations, fragment
codes, photos, and candidate pairs instead of duplicating raw-photo records.
Existing expert decisions are not reset.

Useful options:

```powershell
python manage.py import_raw_fragment_matches --max-fragments 12
python manage.py import_raw_fragment_matches --skip-pipeline
python manage.py import_raw_fragment_matches --skip-matching
python manage.py import_raw_fragment_matches --top-matches 180
python manage.py import_raw_fragment_matches --top-k-per-fragment 40
python manage.py import_raw_fragment_matches --final-top-k-per-fragment 8
python manage.py import_raw_fragment_matches --no-grabcut --workers 1
python manage.py import_raw_fragment_matches --site-prefix AI-DEMO
```

By default the import now keeps up to 120 AI match recommendations, considers up
to 30 prefiltered partner pairs per fragment, and marks up to 6 primary
final-review recommendations per fragment. Use `0` for either per-fragment cap
to disable it for broader exploratory runs.

Generated masks, contours, matching JSON, and overlay previews are written under:

```powershell
archaeofix-backend\archaeofixAI\outputs\db_import
```

Candidate overlay previews that the mobile expert UI can display are copied into
Django media storage.

## Standalone Pipeline Commands

You can still run the image pipeline without touching the database:

```powershell
cd archaeofix-backend\archaeofixAI
python run_pipeline.py --input data\raw --output outputs
python run_matching.py --outputs outputs --matches-output outputs\matches
python generate_match_review_report.py --matches-json outputs\matches\fragment_matches.json
```

The database import command is the preferred path when testing the mobile expert
flow because it persists the results behind the authenticated expert API.
