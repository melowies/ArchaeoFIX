import hashlib
import re
import sys
from collections import defaultdict
from datetime import date
from decimal import Decimal, InvalidOperation
from pathlib import Path

from django.conf import settings
from django.contrib.auth.hashers import make_password
from django.core.files import File
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from django.utils import timezone

from apps.accounts.models import Role, SiteMembership, User
from apps.ceramics.models import CeramicFragment, FragmentActivity, FragmentImage
from apps.fieldwork.models import (
    ContextLocus,
    ExcavationSite,
    FindSpot,
    Team,
    WorkUnit,
    WorkUnitAssignment,
)
from apps.matching.models import AIMatchCandidate


SUPPORTED_IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp"}
LEGACY_AI_DEMO_EMAILS = {
    "ai.demo.supervisor@archaeofix.org",
    "ai.demo.field@archaeofix.org",
    "ai.demo.expert@archaeofix.org",
}
DEFAULT_AI_TOP_K_PER_FRAGMENT = 30
DEFAULT_AI_TOP_MATCHES = 120
DEFAULT_AI_FINAL_TOP_K_PER_FRAGMENT = 6


class Command(BaseCommand):
    help = (
        "Import archaeofixAI/data/raw fragment photos into demo-only fieldwork "
        "records, run the local segmentation/matching pipeline, and persist AI "
        "match candidates for the expert mobile flow."
    )

    SITE_BLUEPRINTS = (
        {
            "slot": "GORDION",
            "name": "AI Demo Gordion North Mound",
            "sector": "North Mound",
            "units": (("A1", "Rim scatter concentration"), ("B2", "Profile join trench")),
        },
        {
            "slot": "CATALHOYUK",
            "name": "AI Demo Catalhoyuk East Area",
            "sector": "East Area",
            "units": (("E1", "Burnished ware bench"), ("F3", "House cluster ceramic spread")),
        },
        {
            "slot": "HATTUSA",
            "name": "AI Demo Hattusa Upper City",
            "sector": "Upper City",
            "units": (("S1", "Survey ceramic grid"), ("T2", "Wall alignment sample row")),
        },
    )

    # Keep the raw-photo import tied to the canonical rich-demo accounts so the
    # mobile app can use the same login list for field, expert, and role-switch
    # testing. If this command runs before seed_rich_demo_data, these users are
    # created with the same credentials used by that seed.
    USER_BLUEPRINTS = (
        {
            "key": "selin",
            "email": "selin.metin@archaeofix.org",
            "full_name": "Selin Metin",
            "password": "ArchaeoFix-Supervisor1",
            "role": Role.Name.SUPERVISOR,
        },
        {
            "key": "emre",
            "email": "emre.korkmaz@archaeofix.org",
            "full_name": "Emre Korkmaz",
            "password": "ArchaeoFix-Supervisor1",
            "role": Role.Name.SUPERVISOR,
        },
        {
            "key": "zeynep",
            "email": "zeynep.sahin@archaeofix.org",
            "full_name": "Zeynep Sahin",
            "password": "ArchaeoFix-Supervisor1",
            "role": Role.Name.SUPERVISOR,
        },
        {
            "key": "derya",
            "email": "derya.akin@archaeofix.org",
            "full_name": "Derya Akin",
            "password": "ArchaeoFix-Mixed1",
            "role": Role.Name.SUPERVISOR,
        },
        {
            "key": "ayse",
            "email": "ayse.kaya@archaeofix.org",
            "full_name": "Ayse Kaya",
            "password": "ArchaeoFix-Field1",
            "role": Role.Name.FIELD_STAFF,
        },
        {
            "key": "mehmet",
            "email": "mehmet.demir@archaeofix.org",
            "full_name": "Mehmet Demir",
            "password": "ArchaeoFix-Field1",
            "role": Role.Name.FIELD_STAFF,
        },
        {
            "key": "elif",
            "email": "elif.yalcin@archaeofix.org",
            "full_name": "Elif Yalcin",
            "password": "ArchaeoFix-Field1",
            "role": Role.Name.FIELD_STAFF,
        },
        {
            "key": "can",
            "email": "can.ozdemir@archaeofix.org",
            "full_name": "Can Ozdemir",
            "password": "ArchaeoFix-Field1",
            "role": Role.Name.FIELD_STAFF,
        },
        {
            "key": "deniz",
            "email": "deniz.arslan@archaeofix.org",
            "full_name": "Deniz Arslan",
            "password": "ArchaeoFix-Field1",
            "role": Role.Name.FIELD_STAFF,
        },
        {
            "key": "burcu",
            "email": "burcu.aktas@archaeofix.org",
            "full_name": "Burcu Aktas",
            "password": "ArchaeoFix-Field1",
            "role": Role.Name.FIELD_STAFF,
        },
        {
            "key": "onur",
            "email": "onur.celik@archaeofix.org",
            "full_name": "Onur Celik",
            "password": "ArchaeoFix-Field1",
            "role": Role.Name.FIELD_STAFF,
        },
        {
            "key": "melis",
            "email": "melis.yildiz@archaeofix.org",
            "full_name": "Melis Yildiz",
            "password": "ArchaeoFix-Field1",
            "role": Role.Name.FIELD_STAFF,
        },
        {
            "key": "kerem",
            "email": "kerem.aydin@archaeofix.org",
            "full_name": "Dr. Kerem Aydin",
            "password": "ArchaeoFix-Expert1",
            "role": Role.Name.EXPERT_ARCHAEOLOGIST,
        },
        {
            "key": "nazli",
            "email": "nazli.tuncer@archaeofix.org",
            "full_name": "Dr. Nazli Tuncer",
            "password": "ArchaeoFix-Expert1",
            "role": Role.Name.EXPERT_ARCHAEOLOGIST,
        },
        {
            "key": "murat",
            "email": "murat.ergin@archaeofix.org",
            "full_name": "Dr. Murat Ergin",
            "password": "ArchaeoFix-Expert1",
            "role": Role.Name.EXPERT_ARCHAEOLOGIST,
        },
        {
            "key": "selda",
            "email": "selda.karaca@archaeofix.org",
            "full_name": "Dr. Selda Karaca",
            "password": "ArchaeoFix-Expert1",
            "role": Role.Name.EXPERT_ARCHAEOLOGIST,
        },
    )

    AI_SITE_MEMBERSHIPS = {
        "GORDION": (
            ("selin", Role.Name.SUPERVISOR),
            ("zeynep", Role.Name.SUPERVISOR),
            ("derya", Role.Name.SUPERVISOR),
            ("ayse", Role.Name.FIELD_STAFF),
            ("mehmet", Role.Name.FIELD_STAFF),
            ("can", Role.Name.FIELD_STAFF),
            ("melis", Role.Name.FIELD_STAFF),
            ("nazli", Role.Name.FIELD_STAFF),
            ("kerem", Role.Name.EXPERT_ARCHAEOLOGIST),
            ("murat", Role.Name.EXPERT_ARCHAEOLOGIST),
            ("elif", Role.Name.EXPERT_ARCHAEOLOGIST),
            ("deniz", Role.Name.EXPERT_ARCHAEOLOGIST),
        ),
        "CATALHOYUK": (
            ("emre", Role.Name.SUPERVISOR),
            ("selin", Role.Name.SUPERVISOR),
            ("can", Role.Name.SUPERVISOR),
            ("ayse", Role.Name.FIELD_STAFF),
            ("mehmet", Role.Name.FIELD_STAFF),
            ("elif", Role.Name.FIELD_STAFF),
            ("deniz", Role.Name.FIELD_STAFF),
            ("melis", Role.Name.FIELD_STAFF),
            ("murat", Role.Name.FIELD_STAFF),
            ("selda", Role.Name.FIELD_STAFF),
            ("kerem", Role.Name.EXPERT_ARCHAEOLOGIST),
            ("nazli", Role.Name.EXPERT_ARCHAEOLOGIST),
            ("zeynep", Role.Name.EXPERT_ARCHAEOLOGIST),
            ("burcu", Role.Name.EXPERT_ARCHAEOLOGIST),
        ),
        "HATTUSA": (
            ("zeynep", Role.Name.SUPERVISOR),
            ("selin", Role.Name.SUPERVISOR),
            ("mehmet", Role.Name.SUPERVISOR),
            ("onur", Role.Name.SUPERVISOR),
            ("elif", Role.Name.FIELD_STAFF),
            ("burcu", Role.Name.FIELD_STAFF),
            ("ayse", Role.Name.EXPERT_ARCHAEOLOGIST),
            ("derya", Role.Name.EXPERT_ARCHAEOLOGIST),
            ("melis", Role.Name.EXPERT_ARCHAEOLOGIST),
            ("nazli", Role.Name.EXPERT_ARCHAEOLOGIST),
            ("selda", Role.Name.EXPERT_ARCHAEOLOGIST),
        ),
    }

    SITE_RECORDERS = {
        "GORDION": "ayse",
        "CATALHOYUK": "elif",
        "HATTUSA": "burcu",
    }

    SITE_REVIEWERS = {
        "GORDION": "kerem",
        "CATALHOYUK": "nazli",
        "HATTUSA": "selda",
    }

    PREFERRED_ACTIVE_AI_SITES = {
        "ayse": "GORDION",
        "elif": "CATALHOYUK",
        "burcu": "HATTUSA",
        "kerem": "GORDION",
        "murat": "GORDION",
        "nazli": "CATALHOYUK",
        "selda": "HATTUSA",
    }

    def add_arguments(self, parser):
        default_raw_dir = settings.ROOT_DIR / "archaeofixAI" / "data" / "raw"
        default_output_dir = settings.ROOT_DIR / "archaeofixAI" / "outputs" / "db_import"
        parser.add_argument("--raw-dir", default=str(default_raw_dir), help="Folder of raw photos.")
        parser.add_argument(
            "--output-dir",
            default=str(default_output_dir),
            help="Pipeline output folder used for masks, contours, matches, and overlays.",
        )
        parser.add_argument(
            "--site-prefix",
            default="AI-DEMO",
            help="Prefix used for demo-only sites and fragment codes.",
        )
        parser.add_argument(
            "--max-fragments",
            type=int,
            default=None,
            help="Import and process only the first N raw photos.",
        )
        parser.add_argument(
            "--skip-pipeline",
            action="store_true",
            help="Import photos only; do not run segmentation or matching.",
        )
        parser.add_argument(
            "--skip-matching",
            action="store_true",
            help="Run segmentation but do not run pair matching or persist candidates.",
        )
        parser.add_argument(
            "--top-matches",
            type=int,
            default=DEFAULT_AI_TOP_MATCHES,
            help="Number of best AI match recommendations to persist.",
        )
        parser.add_argument(
            "--top-k-per-fragment",
            type=int,
            default=DEFAULT_AI_TOP_K_PER_FRAGMENT,
            help=(
                "Prefilter partner pairs kept per fragment before full matching. "
                "Use 0 to disable this cap."
            ),
        )
        parser.add_argument(
            "--final-top-k-per-fragment",
            type=int,
            default=DEFAULT_AI_FINAL_TOP_K_PER_FRAGMENT,
            help=(
                "Primary final-review recommendations kept per fragment. "
                "Use 0 to disable this cap."
            ),
        )
        parser.add_argument("--min-score", type=float, default=0.16)
        parser.add_argument("--workers", type=int, default=1)
        parser.add_argument(
            "--no-grabcut",
            action="store_true",
            help="Disable GrabCut refinement for faster local demo imports.",
        )

    def handle(self, *args, **options):
        raw_dir = Path(options["raw_dir"]).resolve()
        output_dir = Path(options["output_dir"]).resolve()
        site_prefix = self._normalize_prefix(options["site_prefix"])
        image_paths = self._image_paths(raw_dir, options["max_fragments"])

        summary = defaultdict(int)
        with transaction.atomic():
            roles = self._ensure_roles(summary)
            users = self._ensure_users(summary)
            sites, units, find_spots = self._ensure_demo_fieldwork(
                site_prefix,
                roles,
                users,
                summary,
            )
            fragments_by_part_id = self._import_fragments(
                image_paths,
                site_prefix,
                find_spots,
                users,
                summary,
            )
            self._retire_legacy_ai_demo_users(summary)

        if options["skip_pipeline"]:
            self._print_summary(summary, sites, units, fragments_by_part_id, None)
            return

        payload = self._run_pipeline(
            raw_dir=raw_dir,
            output_dir=output_dir,
            max_fragments=options["max_fragments"],
            skip_matching=options["skip_matching"],
            top_matches=options["top_matches"],
            top_k_per_fragment=options["top_k_per_fragment"],
            final_top_k_per_fragment=options["final_top_k_per_fragment"],
            min_score=options["min_score"],
            workers=options["workers"],
            use_grabcut=not options["no_grabcut"],
        )

        if payload is not None:
            with transaction.atomic():
                self._persist_matches(
                    payload=payload,
                    fragments_by_part_id=fragments_by_part_id,
                    ai_root=settings.ROOT_DIR / "archaeofixAI",
                    summary=summary,
                )

        self._print_summary(summary, sites, units, fragments_by_part_id, payload)

    def _image_paths(self, raw_dir, max_fragments):
        if not raw_dir.exists():
            raise CommandError(f"Raw photo folder does not exist: {raw_dir}")

        paths = sorted(
            path
            for path in raw_dir.rglob("*")
            if path.is_file() and path.suffix.lower() in SUPPORTED_IMAGE_SUFFIXES
        )
        if max_fragments is not None:
            paths = paths[:max(0, max_fragments)]
        if not paths:
            raise CommandError(f"No supported images found in {raw_dir}")
        return paths

    def _ensure_roles(self, summary):
        roles = {}
        descriptions = {
            Role.Name.FIELD_STAFF: "Field personnel supporting excavation operations.",
            Role.Name.EXPERT_ARCHAEOLOGIST: "Specialist responsible for expert review.",
            Role.Name.SUPERVISOR: "Supervisor with operational oversight.",
        }
        for role_name, description in descriptions.items():
            role, created = Role.objects.get_or_create(
                name=role_name,
                defaults={"description": description},
            )
            roles[role_name] = role
            self._record(summary, "roles", created)
        return roles

    def _ensure_users(self, summary):
        users = {}
        for definition in self.USER_BLUEPRINTS:
            user, created = User.objects.get_or_create(
                email=definition["email"],
                defaults={
                    "full_name": definition["full_name"],
                    "is_active": True,
                    "password": make_password(definition["password"]),
                },
            )
            updates = []
            if user.full_name != definition["full_name"]:
                user.full_name = definition["full_name"]
                updates.append("full_name")
            if not user.is_active:
                user.is_active = True
                updates.append("is_active")
            if not user.check_password(definition["password"]):
                user.set_password(definition["password"])
                updates.append("password")
            if updates:
                user.save(update_fields=updates + ["updated_at"])
            users[definition["key"]] = user
            self._record(summary, "users", created)
        return users

    def _ensure_demo_fieldwork(self, site_prefix, roles, users, summary):
        today = timezone.localdate()
        sites = {}
        units = []
        find_spots = []
        preferred_active_memberships = {}

        for site_index, blueprint in enumerate(self.SITE_BLUEPRINTS, start=1):
            site_code = f"{site_prefix}-{blueprint['slot']}"
            site, created = ExcavationSite.objects.update_or_create(
                site_code=site_code,
                defaults={
                    "name": blueprint["name"],
                    "description": (
                        "Development-only site for importing raw ceramic photos "
                        "and reviewing AI match candidates."
                    ),
                    "status": ExcavationSite.Status.ACTIVE,
                    "permit_number": f"{site_prefix}-PERMIT-{site_index:02d}",
                    "permit_start_date": date(today.year, 1, 1),
                    "permit_end_date": date(today.year + 1, 12, 31),
                    "created_by": users["selin"],
                    "approved_by": users["selin"],
                    "approved_at": timezone.now(),
                    "rejection_reason": None,
                },
            )
            sites[blueprint["slot"]] = site
            self._record(summary, "sites", created)

            review_team, created = Team.objects.update_or_create(
                site=site,
                name=f"{blueprint['slot'].title()} AI Review Team",
                defaults={
                    "description": "Demo team for raw-photo matching review.",
                    "is_active": True,
                },
            )
            self._record(summary, "teams", created)

            membership_definitions = self.AI_SITE_MEMBERSHIPS[blueprint["slot"]]
            supervisor_key = next(
                (
                    user_key
                    for user_key, role_name in membership_definitions
                    if role_name == Role.Name.SUPERVISOR
                ),
                "selin",
            )
            for user_key, role_name in membership_definitions:
                membership, created = SiteMembership.objects.update_or_create(
                    user=users[user_key],
                    site=site,
                    defaults={
                        "role": roles[role_name],
                        "invited_by": users[supervisor_key]
                        if user_key != supervisor_key
                        else None,
                        "is_active": True,
                        "activated_at": timezone.now(),
                        "deactivated_at": None,
                        "assignment_label": "AI demo import",
                        "summary": (
                            "Demo account for raw-photo match review and role switching."
                        ),
                    },
                )
                self._record(summary, "memberships", created)
                reviewer_key = self.SITE_REVIEWERS.get(blueprint["slot"])
                recorder_key = self.SITE_RECORDERS.get(blueprint["slot"])
                preferred_site_slot = self.PREFERRED_ACTIVE_AI_SITES.get(user_key)
                if (
                    user_key in (reviewer_key, recorder_key)
                    or preferred_site_slot == blueprint["slot"]
                ):
                    preferred_active_memberships.setdefault(user_key, membership)

            for unit_index, (slot, title) in enumerate(blueprint["units"], start=1):
                context_code = f"CTX-{site_index}{unit_index}0"
                unit, created = WorkUnit.objects.update_or_create(
                    unit_code=f"{site_code}-{slot}-{context_code}",
                    defaults={
                        "site": site,
                        "team": review_team,
                        "title": title,
                        "sector": blueprint["sector"],
                        "trench": slot,
                        "layer": f"L{unit_index}",
                        "context_code": context_code,
                        "qr_value": f"qr:{site_code.lower()}:{slot.lower()}:{context_code.lower()}",
                        "description": f"{title} used for AI matching demo fragments.",
                        "status": WorkUnit.Status.IN_REVIEW,
                    },
                )
                units.append(unit)
                self._record(summary, "units", created)
                recorder_key = self.SITE_RECORDERS[blueprint["slot"]]
                reviewer_key = self.SITE_REVIEWERS[blueprint["slot"]]
                self._ensure_unit_assignment(
                    unit,
                    users[recorder_key],
                    WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
                )
                self._ensure_unit_assignment(
                    unit,
                    users[reviewer_key],
                    WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST,
                )

                for locus_index in range(1, 3):
                    context, created = ContextLocus.objects.update_or_create(
                        site=site,
                        work_unit=unit,
                        code=f"{context_code}-L{locus_index}",
                        defaults={
                            "title": f"{title} Locus {locus_index}",
                            "description": (
                                f"Demo locus {locus_index} for raw-photo matching imports."
                            ),
                        },
                    )
                    self._record(summary, "contexts", created)
                    find_spot, created = FindSpot.objects.update_or_create(
                        site=site,
                        work_unit=unit,
                        context_locus=context,
                        spot_code=f"{slot}-FS{locus_index}",
                        defaults={
                            "title": f"{title} Find Spot {locus_index}",
                            "operational_note": "Created by the raw-photo import command.",
                            "input_method": FindSpot.InputMethod.MANUAL,
                            "qr_value": "",
                            "sector": unit.sector,
                            "trench": unit.trench,
                            "layer": unit.layer,
                            "manual_description": (
                                f"Development find spot for {context.code}."
                            ),
                        },
                    )
                    find_spots.append(find_spot)
                    self._record(summary, "find_spots", created)

        for user_key, membership in preferred_active_memberships.items():
            user = users[user_key]
            current_site_code = ""
            if user.active_membership_id:
                current_site_code = (
                    SiteMembership.objects.filter(pk=user.active_membership_id)
                    .values_list("site__site_code", flat=True)
                    .first()
                    or ""
                )
            if not current_site_code.startswith(site_prefix):
                user.active_membership = membership
                user.save(update_fields=("active_membership", "updated_at"))

        return sites, units, find_spots

    def _ensure_unit_assignment(self, unit, user, assignment_role):
        WorkUnitAssignment.objects.update_or_create(
            work_unit=unit,
            user=user,
            assignment_role=assignment_role,
            defaults={"is_active": True, "assigned_at": timezone.now()},
        )

    def _import_fragments(self, image_paths, site_prefix, find_spots, users, summary):
        fragments_by_part_id = {}
        for index, image_path in enumerate(image_paths):
            part_id = self._safe_stem(image_path)
            digest = self._sha1(image_path)
            find_spot = find_spots[index % len(find_spots)]
            site_slot = self._site_slot_from_code(site_prefix, find_spot.site.site_code)
            field_user = users[self.SITE_RECORDERS[site_slot]]
            expert_user = users[self.SITE_REVIEWERS[site_slot]]
            fragment_code = f"{site_prefix}-FR-{digest[:10].upper()}"
            defaults = {
                "title": f"Raw fragment photo {image_path.stem}",
                "description": (
                    "Raw ceramic fragment photo imported from "
                    f"archaeofixAI/data/raw/{image_path.name}."
                ),
                "material": "Ceramic",
                "color": self._image_color_label(image_path),
                "condition_note": "",
                "fragment_part": "",
                "field_note": (
                    "Development import source="
                    f"{image_path.name}; sha1={digest}."
                ),
                "captured_qr_value": "",
                "capture_source": CeramicFragment.CaptureSource.MANUAL,
                "status": CeramicFragment.Status.PENDING_REVIEW,
                "site": find_spot.site,
                "work_unit": find_spot.work_unit,
                "find_spot": find_spot,
                "created_by": field_user,
                "current_reviewer": expert_user,
                "submitted_for_review_at": timezone.now(),
                "finalized_at": None,
            }
            fragment, created = CeramicFragment.objects.get_or_create(
                fragment_code=fragment_code,
                defaults=defaults,
            )
            if not created:
                update_fields = []
                for field_name in (
                    "title",
                    "description",
                    "material",
                    "color",
                    "condition_note",
                    "fragment_part",
                    "field_note",
                    "captured_qr_value",
                    "capture_source",
                    "site",
                    "work_unit",
                    "find_spot",
                    "created_by",
                ):
                    incoming = defaults[field_name]
                    if getattr(fragment, field_name) != incoming:
                        setattr(fragment, field_name, incoming)
                        update_fields.append(field_name)
                reviewer_is_legacy_ai_user = (
                    fragment.current_reviewer is not None
                    and fragment.current_reviewer.email.lower() in LEGACY_AI_DEMO_EMAILS
                )
                if fragment.current_reviewer_id is None or reviewer_is_legacy_ai_user:
                    fragment.current_reviewer = expert_user
                    update_fields.append("current_reviewer")
                if fragment.submitted_for_review_at is None:
                    fragment.submitted_for_review_at = defaults["submitted_for_review_at"]
                    update_fields.append("submitted_for_review_at")
                if fragment.status in (
                    CeramicFragment.Status.DRAFT,
                    CeramicFragment.Status.PHOTOS_UPLOADED,
                    CeramicFragment.Status.QR_LINKED,
                ):
                    fragment.status = CeramicFragment.Status.PENDING_REVIEW
                    update_fields.append("status")
                if update_fields:
                    fragment.save(update_fields=update_fields + ["updated_at"])
            self._record(summary, "fragments", created)
            fragments_by_part_id[part_id] = fragment
            self._ensure_fragment_image(fragment, image_path, field_user, summary)
            self._ensure_import_activity(fragment, field_user, image_path)
        return fragments_by_part_id

    def _site_slot_from_code(self, site_prefix, site_code):
        slot = str(site_code).replace(f"{site_prefix}-", "", 1)
        if slot not in self.SITE_RECORDERS:
            return "GORDION"
        return slot

    def _ensure_fragment_image(self, fragment, image_path, field_user, summary):
        image = fragment.images.filter(image_order=0).first()
        if image is None:
            image = FragmentImage(
                fragment=fragment,
                is_primary=True,
                caption=f"Raw import: {image_path.name}",
                image_order=0,
                uploaded_by=field_user,
            )
            with image_path.open("rb") as handle:
                image.file_path.save(image_path.name, File(handle), save=True)
            summary["fragment_images_created"] += 1
            return

        image.is_primary = True
        image.caption = f"Raw import: {image_path.name}"
        if (
            image.uploaded_by is None
            or image.uploaded_by.email.lower() in LEGACY_AI_DEMO_EMAILS
        ):
            image.uploaded_by = field_user
        image.save(update_fields=("is_primary", "caption", "uploaded_by", "updated_at"))
        if not image.file_path or not image.file_path.storage.exists(image.file_path.name):
            with image_path.open("rb") as handle:
                image.file_path.save(image_path.name, File(handle), save=True)
            summary["fragment_images_restored"] += 1

    def _ensure_import_activity(self, fragment, field_user, image_path):
        metadata = {
            "source": "raw_fragment_import",
            "source_file": image_path.name,
        }
        if not FragmentActivity.objects.filter(
            fragment=fragment,
            action=FragmentActivity.Action.CREATED,
            metadata__source="raw_fragment_import",
        ).exists():
            FragmentActivity.objects.create(
                fragment=fragment,
                site=fragment.site,
                actor=field_user,
                action=FragmentActivity.Action.CREATED,
                description=f"{fragment.fragment_code} imported from raw photo.",
                metadata=metadata,
            )
        else:
            FragmentActivity.objects.filter(
                fragment=fragment,
                action=FragmentActivity.Action.CREATED,
                metadata__source="raw_fragment_import",
                actor__email__in=LEGACY_AI_DEMO_EMAILS,
            ).update(actor=field_user)
        if not FragmentActivity.objects.filter(
            fragment=fragment,
            action=FragmentActivity.Action.PHOTO_ADDED,
            metadata__source="raw_fragment_import",
        ).exists():
            FragmentActivity.objects.create(
                fragment=fragment,
                site=fragment.site,
                actor=field_user,
                action=FragmentActivity.Action.PHOTO_ADDED,
                description=f"Raw photo attached to {fragment.fragment_code}.",
                metadata=metadata,
            )
        else:
            FragmentActivity.objects.filter(
                fragment=fragment,
                action=FragmentActivity.Action.PHOTO_ADDED,
                metadata__source="raw_fragment_import",
                actor__email__in=LEGACY_AI_DEMO_EMAILS,
            ).update(actor=field_user)

    def _retire_legacy_ai_demo_users(self, summary):
        legacy_users = User.objects.filter(
            email__in=LEGACY_AI_DEMO_EMAILS,
            is_superuser=False,
        )
        legacy_count = legacy_users.count()
        if legacy_count == 0:
            return

        protected_fragment_count = CeramicFragment.objects.filter(
            created_by__in=legacy_users
        ).count()
        if protected_fragment_count:
            summary["legacy_ai_users_skipped"] += legacy_count
            return

        legacy_users.delete()
        summary["legacy_ai_users_deleted"] += legacy_count

    def _run_pipeline(
        self,
        raw_dir,
        output_dir,
        max_fragments,
        skip_matching,
        top_matches,
        top_k_per_fragment,
        final_top_k_per_fragment,
        min_score,
        workers,
        use_grabcut,
    ):
        ai_root = settings.ROOT_DIR / "archaeofixAI"
        if str(ai_root) not in sys.path:
            sys.path.insert(0, str(ai_root))

        try:
            from archaeofix_segmentation import PipelineConfig, process_folder
            from archaeofix_segmentation.matching import MatchingConfig, match_output_root
        except Exception as exc:
            raise CommandError(
                "The AI pipeline dependencies are not available. Install backend "
                "requirements first, then rerun this command."
            ) from exc

        output_dir.mkdir(parents=True, exist_ok=True)
        self.stdout.write(f"Running segmentation for {raw_dir} -> {output_dir}")
        process_folder(
            input_dir=raw_dir,
            output_root=output_dir,
            config=PipelineConfig(
                use_grabcut=use_grabcut,
                save_qc_montage=False,
            ),
            limit=max_fragments,
            project_root=ai_root,
            source_type="raw_fragment_import",
        )
        if skip_matching:
            return None

        self.stdout.write("Running pairwise fragment matching.")
        top_matches = max(0, int(top_matches))
        _, payload = match_output_root(
            output_root=output_dir,
            matches_output_dir=output_dir / "matches",
            config=MatchingConfig(
                top_k_per_fragment=(
                    None if top_k_per_fragment <= 0 else top_k_per_fragment
                ),
                top_matches=top_matches,
                top_overlays=top_matches,
                final_top_k_per_fragment=(
                    None
                    if final_top_k_per_fragment <= 0
                    else final_top_k_per_fragment
                ),
                min_output_score=min_score,
                workers=max(1, workers),
            ),
            project_root=ai_root,
            limit=max_fragments,
        )
        return payload

    def _persist_matches(self, payload, fragments_by_part_id, ai_root, summary):
        directional_matches = defaultdict(list)
        for raw_match in payload.get("matches", []):
            fragment_a = fragments_by_part_id.get(str(raw_match.get("fragment_a_id")))
            fragment_b = fragments_by_part_id.get(str(raw_match.get("fragment_b_id")))
            if fragment_a is None or fragment_b is None or fragment_a.id == fragment_b.id:
                continue
            directional_matches[fragment_a.id].append((fragment_a, fragment_b, raw_match, False))
            directional_matches[fragment_b.id].append((fragment_b, fragment_a, raw_match, True))

        touched_source_ids = set()
        for source_id, rows in directional_matches.items():
            rows.sort(key=lambda row: float(row[2].get("match_score") or 0.0), reverse=True)
            for rank, (source, candidate_fragment, raw_match, reversed_direction) in enumerate(rows, start=1):
                candidate, created = AIMatchCandidate.objects.update_or_create(
                    source_fragment=source,
                    candidate_fragment=candidate_fragment,
                    defaults={
                        "score": self._score_decimal(raw_match.get("match_score")),
                        "merge_score": self._score_decimal_or_none(
                            raw_match.get("contact_length_ratio")
                        ),
                        "confidence": self._score_decimal_or_none(
                            raw_match.get("confidence", raw_match.get("match_score"))
                        ),
                        "reconstruction_score": self._score_decimal_or_none(
                            (raw_match.get("score_components") or {}).get("geometry_score")
                            or raw_match.get("match_score")
                        ),
                        "suggestion_source": AIMatchCandidate.SuggestionSource.AI,
                        "rank_order": rank,
                        "reason": self._match_reason(raw_match, source, candidate_fragment),
                        "pipeline_status": str(raw_match.get("status") or ""),
                        "pipeline_version": (
                            f"{payload.get('task', 'fragment_edge_matching')}:"
                            f"{payload.get('schema_version', '1.0')}"
                        ),
                        "pipeline_payload": self._payload_for_direction(
                            raw_match,
                            reversed_direction,
                        ),
                        "generated_at": timezone.now(),
                    },
                )
                self._store_preview(candidate, raw_match, ai_root)
                self._record(summary, "ai_match_candidates", created)
                touched_source_ids.add(source.id)

        if touched_source_ids:
            CeramicFragment.objects.filter(
                id__in=touched_source_ids,
                status=CeramicFragment.Status.PENDING_REVIEW,
            ).update(status=CeramicFragment.Status.AI_SUGGESTED)

    def _payload_for_direction(self, raw_match, reversed_direction):
        payload = dict(raw_match)
        payload["direction"] = "b_to_a" if reversed_direction else "a_to_b"
        payload["source_match_id"] = raw_match.get("match_id")
        if reversed_direction:
            payload["fragment_a_id"] = raw_match.get("fragment_b_id")
            payload["fragment_b_id"] = raw_match.get("fragment_a_id")
            payload["edge_candidate_a_id"] = raw_match.get("edge_candidate_b_id")
            payload["edge_candidate_b_id"] = raw_match.get("edge_candidate_a_id")
        return payload

    def _store_preview(self, candidate, raw_match, ai_root):
        raw_overlay = (raw_match.get("outputs") or {}).get("overlay")
        if not raw_overlay:
            return
        overlay_path = Path(str(raw_overlay))
        if not overlay_path.is_absolute():
            overlay_path = (ai_root / overlay_path).resolve()
        if not overlay_path.exists():
            return

        if candidate.reconstruction_preview:
            candidate.reconstruction_preview.delete(save=False)
        with overlay_path.open("rb") as handle:
            candidate.reconstruction_preview.save(overlay_path.name, File(handle), save=True)

    def _match_reason(self, raw_match, source, candidate_fragment):
        status = self._display_status(raw_match.get("status"))
        contact = raw_match.get("contact_length_ratio")
        gap = raw_match.get("edge_gap_mean_px")
        parts = [f"{status} from the local fragment-edge matching pipeline."]
        if contact is not None:
            parts.append(f"Contact ratio {float(contact):.2f}.")
        if gap is not None:
            parts.append(f"Mean edge gap {float(gap):.2f}px.")
        parts.append(
            f"Possible combination: {source.fragment_code} + "
            f"{candidate_fragment.fragment_code}."
        )
        return " ".join(parts)

    def _score_decimal(self, value):
        normalized = self._score_decimal_or_none(value)
        return normalized if normalized is not None else Decimal("0.00000")

    def _score_decimal_or_none(self, value):
        if value in (None, ""):
            return None
        try:
            decimal_value = Decimal(str(value))
        except (InvalidOperation, ValueError):
            return None
        decimal_value = max(Decimal("0"), min(Decimal("1"), decimal_value))
        return decimal_value.quantize(Decimal("0.00001"))

    def _image_color_label(self, image_path):
        try:
            from PIL import Image

            with Image.open(image_path) as image:
                image = image.convert("RGB")
                image.thumbnail((96, 96))
                pixels = list(image.getdata())
            if not pixels:
                return "Unspecified"
            red = sum(pixel[0] for pixel in pixels) / len(pixels)
            green = sum(pixel[1] for pixel in pixels) / len(pixels)
            blue = sum(pixel[2] for pixel in pixels) / len(pixels)
        except Exception:
            return "Unspecified"

        if max(red, green, blue) - min(red, green, blue) < 18:
            return "Gray-buff"
        if red > green * 1.08 and red > blue * 1.15:
            return "Reddish brown"
        if red > 150 and green > 125 and blue < 115:
            return "Buff ware"
        if blue > red and green > red:
            return "Cool gray"
        return "Mixed ceramic fabric"

    def _sha1(self, path):
        digest = hashlib.sha1()
        with path.open("rb") as handle:
            for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                digest.update(chunk)
        return digest.hexdigest()

    def _safe_stem(self, path):
        stem = re.sub(r"[^A-Za-z0-9._-]+", "_", path.stem).strip("._-")
        return stem or "part"

    def _normalize_prefix(self, value):
        prefix = re.sub(r"[^A-Za-z0-9-]+", "-", str(value or "AI-DEMO")).strip("-")
        return (prefix or "AI-DEMO").upper()

    def _display_status(self, value):
        normalized = str(value or "review_candidate").replace("_", " ").strip()
        return normalized[:1].upper() + normalized[1:] if normalized else "Review candidate"

    def _record(self, summary, key, created):
        summary[f"{key}_{'created' if created else 'reused'}"] += 1

    def _print_summary(self, summary, sites, units, fragments_by_part_id, payload):
        self.stdout.write(self.style.SUCCESS("Raw fragment import ready."))
        self.stdout.write(f"Sites: {len(sites)} | Units: {len(units)}")
        self.stdout.write(f"Imported fragments: {len(fragments_by_part_id)}")
        self.stdout.write(
            "Photos created/restored: "
            f"{summary['fragment_images_created']}/"
            f"{summary['fragment_images_restored']}"
        )
        if payload is not None:
            self.stdout.write(
                "Matching payload: "
                f"{payload.get('match_count', 0)} kept matches from "
                f"{payload.get('pair_count', 0)} checked pairs"
            )
            self.stdout.write(
                "AI candidates created/reused: "
                f"{summary['ai_match_candidates_created']}/"
                f"{summary['ai_match_candidates_reused']}"
            )
        self.stdout.write("Demo expert logins:")
        self.stdout.write("  kerem.aydin@archaeofix.org / ArchaeoFix-Expert1")
        self.stdout.write("  nazli.tuncer@archaeofix.org / ArchaeoFix-Expert1")
        self.stdout.write("  murat.ergin@archaeofix.org / ArchaeoFix-Expert1")
        self.stdout.write("  selda.karaca@archaeofix.org / ArchaeoFix-Expert1")
        self.stdout.write("No AI-only login is created by this command.")
